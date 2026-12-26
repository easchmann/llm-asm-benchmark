/* spark_rkupdate: 
   void spark_rkupdate(long n, const double *s0, double *s, const double *flux, 
                       double dt, double dx, double c1, double c2, double c3, 
                       double smalldens, double smalle)
*/
    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    pushq %rbp
    movq  %rsp, %rbp
    subq  $64, %rsp

    /* Save the arguments in callee-saved registers (System V: we can freely use %r12-%r15, %rbx and %rbp).
       But we only need a few; we'll keep n in %r12, s0 in %r13, s in %r14, flux in %r15. */
    movq  %rdi, %r12          # n
    movq  %rsi, %r13          # s0
    movq  %rdx, %r14          # s
    movq  %rcx, %r15          # flux

    /* Move floating-point arguments to stack or xmm registers? They arrive in xmm0..xmm7:
       xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle
       We’ll store them into local variables on stack for later. */
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    movsd %xmm4, -40(%rbp)
    movsd %xmm5, -48(%rbp)
    movsd %xmm6, -56(%rbp)

    /* Precompute factor = dt/dx */
    movsd -8(%rbp), %xmm0
    divsd -16(%rbp), %xmm0
    movsd %xmm0, -64(%rbp)    # dt/dx

    /* Load constants that we will need repeatedly into ymm registers */
    vbroadcastsd -24(%rbp), %ymm10   # c1 in all lanes
    vbroadcastsd -32(%rbp), %ymm11   # c2
    vbroadcastsd -40(%rbp), %ymm12   # c3
    vbroadcastsd -48(%rbp), %ymm13   # smalldens
    vbroadcastsd -56(%rbp), %ymm14   # smalle

    /* Loop over i = 0 .. n-1 */
    xorq %rbx, %rbx          # i = 0
.Lloop:
    cmpq %r12, %rbx
    jge .Ldone

    /* Base addresses for cell i */
    movq %rbx, %rax
    imulq $48, %rax          # 6 doubles per cell = 48 bytes
    leaq (%r13,%rax), %rcx   # pointer to s0[6*i]
    leaq (%r14,%rax), %rdx   # pointer to s[6*i]

    /* Load s0 values: rho0, vx0, vy0, vz0, E0 (5 components, ignore e0) */
    vmovupd (%rcx), %ymm0     # ymm0 = [rho0, vx0, vy0, vz0, E0, x, x, x] (we may load 4 but it's fine)

    /* We need the first 5 doubles */
    vmovupd (%rcx), %ymm1       # keep a copy
    vextractf128 $1, %ymm1, %xmm2
    vmovsd %xmm0, %xmm3
    # Better: load into xmm for 4, then next.
    # Let's do explicit SSE style: 
    movsd 0(%rcx), %xmm0       # rho0
    movsd 8(%rcx), %xmm1       # vx0
    movsd 16(%rcx), %xmm2      # vy0
    movsd 24(%rcx), %xmm3      # vz0
    movsd 32(%rcx), %xmm4      # E0

    /* Compute U0 = [rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0] */
    mulsd %xmm0, %xmm1   # rho0*vx0
    mulsd %xmm0, %xmm2   # rho0*vy0
    mulsd %xmm0, %xmm3   # rho0*vz0
    mulsd %xmm0, %xmm4   # rho0*E0
    /* xmm0=rho0, xmm1=rho0*vx0, xmm2=rho0*vy0, xmm3=rho0*vz0, xmm4=rho0*E0 */
    /* We'll stash into local stack: U0[0..4] at -96, -88, -80, -72, -64? Actually use part of stack */
    movsd %xmm0, -96(%rbp)
    movsd %xmm1, -88(%rbp)
    movsd %xmm2, -80(%rbp)
    movsd %xmm3, -72(%rbp)
    movsd %xmm4, -64(%rbp)   // now overwrite earlier? we'll use fresh locations

    /* Load s values for current cell: rho, vx, vy, vz, E */
    movsd 0(%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd 16(%rdx), %xmm2
    movsd 24(%rdx), %xmm3
    movsd 32(%rdx), %xmm4

    /* Compute Us = [rho, rho*vx, rho*vy, rho*vz, rho*E] */
    mulsd %xmm0, %xmm1
    mulsd %xmm0, %xmm2
    mulsd %xmm0, %xmm3
    mulsd %xmm0, %xmm4
    /* xmm0=rho, xmm1,2,3,4 = Us[0..4] */
    movsd %xmm0, -80(%rbp)  // reuse area
    movsd %xmm1, -72(%rbp)
    movsd %xmm2, -64(%rbp)
    movsd %xmm3, -56(%rbp)
    movsd %xmm4, -48(%rbp)

    /* Now compute flux difference: flux[i+1] - flux[i] for k=0..4
       flux index = 5*f + k. Face f = i and i+1.
       We'll compute each component separately.  */
    leaq (%r15,%rbx,8), %rax  # flux + i*8 (face i)
    leaq 40(%rax), %rcx        # flux + (i+1)*5*8 ? Actually 5 doubles = 40 bytes.
    # At %rax points to flux[i][0], %rcx to flux[i+1][0].

    /* For each k, load flux[i+1][k] - flux[i][k] into xmm5 */
    movsd 0(%rcx), %xmm5
    subsd 0(%rax), %xmm5
    movsd %xmm5, -32(%rbp)     // diff0
    movsd 8(%rcx), %xmm5
    subsd 8(%rax), %xmm5
    movsd %xmm5, -24(%rbp)     // diff1
    movsd 16(%rcx), %xmm5
    subsd 16(%rax), %xmm5
    movsd %xmm5, -16(%rbp)     // diff2
    movsd 24(%rcx), %xmm5
    subsd 24(%rax), %xmm5
    movsd %xmm5, -8(%rbp)      // diff3
    movsd 32(%rcx), %xmm5
    subsd 32(%rax), %xmm5
    movsd %xmm5, 0(%rbp)       // diff4

    /* Now compute W[k] = c1*U0[k] + c2*Us[k] + c3 * (-(dt/dx)*diff[k]) */
    /* We'll compute for k=0..4 */
    /* k=0 */
    movsd -96(%rbp), %xmm0   # U0[0]
    movsd -80(%rbp), %xmm1   # Us[0]
    movsd -32(%rbp), %xmm2   # diff0
    mulsd -24(%rbp), %xmm2   # precompute dt/dx? Actually we stored it at -64 before but now we overwrote... 
    /* Recompute dt/dx on the fly: load dt and dx from stack */
    movsd -8(%rbp), %xmm3    # dt
    divsd -16(%rbp), %xmm3   # dt/dx
    mulsd %xmm3, %xmm2       # (dt/dx)*diff0
    xorpd %xmm4, %xmm4
    subsd %xmm2, %xmm4       # -(dt/dx)*diff0
    mulsd -24(%rbp), %xmm0  # c1*U0[0]    (we loaded c1 there? Actually c1 is at -24? We store dt/dx at -64? We're overwriting; better to keep constants in xmm regs.
    # This is getting messy. Let's store dt/dx once in a preserved register e.g., %xmm15.
    /* Instead of stack juggling, let's recompute dt/dx and keep it in xmm15 */
    movsd -8(%rbp), %xmm15
    divsd -16(%rbp), %xmm15   # dt/dx

    /* Now do k=0 */
    movsd -96(%rbp), %xmm0   # U0[0]
    movsd -80(%rbp), %xmm1   # Us[0]
    movsd -32(%rbp), %xmm2   # diff0
    mulsd %xmm15, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3       # - (dt/dx)*diff0
    mulsd (c1), %xmm0        # but we need c1 constant; we can load from stack -24? Actually we store c1 at -24 earlier, but we overwrote it. Better keep c1,c2,c3 in ymm10,11,12 as earlier.
    /* Oops I realize we did vbroadcastsd earlier, we can use scalar extracts from ymm10..12 */
    vmovsd %xmm10, %xmm4     # c1
    mulsd %xmm4, %xmm0
    vmovsd %xmm11, %xmm4     # c2
    mulsd %xmm4, %xmm1
    vmovsd %xmm12, %xmm4     # c3
    mulsd %xmm4, %xmm3
    addsd %xmm0, %xmm1
    addsd %xmm3, %xmm1
    movsd %xmm1, -64(%rbp)   # W[0]

    /* k=1 */
    movsd -88(%rbp), %xmm0   # U0[1]
    movsd -72(%rbp), %xmm1   # Us[1]
    movsd -24(%rbp), %xmm2   # diff1
    mulsd %xmm15, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3
    vmovsd %xmm10, %xmm4
    mulsd %xmm4, %xmm0
    vmovsd %xmm11, %xmm4
    mulsd %xmm4, %xmm1
    vmovsd %xmm12, %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm0, %xmm1
    addsd %xmm3, %xmm1
    movsd %xmm1, -56(%rbp)   # W[1]

    /* k=2 */
    movsd -80(%rbp), %xmm0   # U0[2]
    movsd -64(%rbp), %xmm1   # Us[2]
    movsd -16(%rbp), %xmm2   # diff2
    mulsd %xmm15, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3
    vmovsd %xmm10, %xmm4
    mulsd %xmm4, %xmm0
    vmovsd %xmm11, %xmm4
    mulsd %xmm4, %xmm1
    vmovsd %xmm12, %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm0, %xmm1
    addsd %xmm3, %xmm1
    movsd %xmm1, -48(%rbp)   # W[2]

    /* k=3 */
    movsd -72(%rbp), %xmm0   # U0[3]
    movsd -56(%rbp), %xmm1   # Us[3]
    movsd -8(%rbp), %xmm2    # diff3
    mulsd %xmm15, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3
    vmovsd %xmm10, %xmm4
    mulsd %xmm4, %xmm0
    vmovsd %xmm11, %xmm4
    mulsd %xmm4, %xmm1
    vmovsd %xmm12, %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm0, %xmm1
    addsd %xmm3, %xmm1
    movsd %xmm1, -40(%rbp)   # W[3]

    /* k=4 */
    movsd -64(%rbp), %xmm0   # U0[4]
    movsd -48(%rbp), %xmm1   # Us[4]
    movsd 0(%rbp), %xmm2     # diff4
    mulsd %xmm15, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3
    vmovsd %xmm10, %xmm4
    mulsd %xmm4, %xmm0
    vmovsd %xmm11, %xmm4
    mulsd %xmm4, %xmm1
    vmovsd %xmm12, %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm0, %xmm1
    addsd %xmm3, %xmm1
    movsd %xmm1, -32(%rbp)   # W[4]

    /* Now compute new state values */
    /* rho' = max(W[0], smalldens) */
    movsd -64(%rbp), %xmm0
    vmovsd %xmm13, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 0(%rdx)      # store rho'

    /* vx' = W[1]/rho' */
    movsd -56(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 8(%rdx)

    /* vy' */
    movsd -48(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 16(%rdx)

    /* vz' */
    movsd -40(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 24(%rdx)

    /* E' = max(W[4]/rho', smalle) */
    movsd -32(%rbp), %xmm1
    divsd %xmm0, %xmm1
    vmovsd %xmm14, %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, 32(%rdx)      # store E'

    /* compute e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) */
    movsd 8(%rdx), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%rdx), %xmm3
    mulsd %xmm3, %xmm3
    movsd 24(%rdx), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm3, %xmm2
    addsd %xmm4, %xmm2
    mulsd %xmm2, %xmm14       # But we need 0.5 factor, let's use constant
    /* Use immediate 0.5 */
    movsd .Lhalf(%rip), %xmm3
    mulsd %xmm3, %xmm2        # 0.5*sum
    movsd 32(%rdx), %xmm4     # E'
    subsd %xmm2, %xmm4
    vmovsd %xmm14, %xmm2      # smalle
    maxsd %xmm2, %xmm4
    movsd %xmm4, 40(%rdx)     # store e'

    /* loop increment */
    incq %rbx
    jmp .Lloop

.Ldone:
    leave
    ret

.section .rodata
.Lhalf:
    .double 0.5
.size spark_rkupdate, .-spark_rkupdate
