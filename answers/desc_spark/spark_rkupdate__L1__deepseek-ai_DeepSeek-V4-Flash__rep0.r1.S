    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # Arguments: rdi=n, rsi=s0, rdx=s, rcx=flux, xmm0=dt, xmm1=dx,
    #            xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    subq   $80, %rsp

    # constants
    movsd  %xmm0, %xmm7
    divsd  %xmm1, %xmm7          # xmm7 = dt/dx
    movapd %xmm2, %xmm8          # c1
    movapd %xmm3, %xmm9          # c2
    movapd %xmm4, %xmm10         # c3
    movapd %xmm7, %xmm11         # dt/dx
    movapd %xmm5, %xmm12         # smalldens
    movapd %xmm6, %xmm13         # smalle

    xor    %r8, %r8              # i = 0

.Lloop:
    cmp    %rdi, %r8
    jae    .Ldone

    # offsets
    mov    %r8, %r9
    imul   $48, %r9, %r9         # cell byte offset
    mov    %r8, %r10
    imul   $40, %r10, %r10       # face byte offset for flux[i]

    # pointers
    lea    (%rsi,%r9), %rax      # s0 cell
    lea    (%rdx,%r9), %rbx      # s cell
    lea    (%rcx,%r10), %r11     # flux[i]
    lea    40(%r11), %r12        # flux[i+1]

    # load s0
    movsd  (%rax), %xmm0         # rho0
    movsd  8(%rax), %xmm1        # vx0
    movsd  16(%rax), %xmm2       # vy0
    movsd  24(%rax), %xmm3       # vz0
    movsd  32(%rax), %xmm4       # E0

    # load s (we'll use xmm14, xmm15, and temporary)
    movsd  (%rbx), %xmm5         # rho
    movsd  8(%rbx), %xmm6        # vx
    movsd  16(%rbx), %xmm14      # vy
    movsd  24(%rbx), %xmm15      # vz
    movsd  32(%rbx), %xmm7       # E (xmm7 now free)

    # Compute U0 and Us, store on stack
    movsd  %xmm0, (%rsp)         # U0[0]
    movsd  %xmm0, %xmm14         # reuse
    mulsd  %xmm1, %xmm14
    movsd  %xmm14, 8(%rsp)       # U0[1]
    movsd  %xmm0, %xmm14
    mulsd  %xmm2, %xmm14
    movsd  %xmm14, 16(%rsp)      # U0[2]
    movsd  %xmm0, %xmm14
    mulsd  %xmm3, %xmm14
    movsd  %xmm14, 24(%rsp)      # U0[3]
    movsd  %xmm0, %xmm14
    mulsd  %xmm4, %xmm14
    movsd  %xmm14, 32(%rsp)      # U0[4]

    movsd  %xmm5, 40(%rsp)       # Us[0]
    movsd  %xmm5, %xmm14
    mulsd  %xmm6, %xmm14
    movsd  %xmm14, 48(%rsp)      # Us[1]
    movsd  %xmm5, %xmm14
    mulsd  %xmm7, %xmm14         # rho*vy? we lost vy, use xmm14 from earlier? We have xmm14 = vy from s, but we overwrote.
    # Better: use the values loaded from s directly.
    movsd  16(%rbx), %xmm14      # vy
    movsd  %xmm5, %xmm15
    mulsd  %xmm14, %xmm15
    movsd  %xmm15, 56(%rsp)      # Us[2]
    movsd  24(%rbx), %xmm14      # vz
    movsd  %xmm5, %xmm15
    mulsd  %xmm14, %xmm15
    movsd  %xmm15, 64(%rsp)      # Us[3]
    movsd  32(%rbx), %xmm14      # E
    movsd  %xmm5, %xmm15
    mulsd  %xmm14, %xmm15
    movsd  %xmm15, 72(%rsp)      # Us[4]

    # Now compute W[0..4] = c1*U0[k] + c2*Us[k] + c3 * (-(dt/dx)*(flux[i+1][k]-flux[i][k]))
    # We'll compute into xmm registers and eventually store to stack for rho', etc.

    # W[0]
    movsd  (%rsp), %xmm0
    mulsd  %xmm8, %xmm0
    movsd  40(%rsp), %xmm1
    mulsd  %xmm9, %xmm1
    addsd  %xmm1, %xmm0
    movsd  (%r12), %xmm1
    movsd  (%r11), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm11, %xmm1
    mulsd  %xmm10, %xmm1
    subsd  %xmm1, %xmm0
    movsd  %xmm0, 80(%rsp)       # W[0]

    # W[1]
    movsd  8(%rsp), %xmm0
    mulsd  %xmm8, %xmm0
    movsd  48(%rsp), %xmm1
    mulsd  %xmm9, %xmm1
    addsd  %xmm1, %xmm0
    movsd  8(%r12), %xmm1
    movsd  8(%r11), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm11, %xmm1
    mulsd  %xmm10, %xmm1
    subsd  %xmm1, %xmm0
    movsd  %xmm0, 88(%rsp)

    # W[2]
    movsd  16(%rsp), %xmm0
    mulsd  %xmm8, %xmm0
    movsd  56(%rsp), %xmm1
    mulsd  %xmm9, %xmm1
    addsd  %xmm1, %xmm0
    movsd  16(%r12), %xmm1
    movsd  16(%r11), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm11, %xmm1
    mulsd  %xmm10, %xmm1
    subsd  %xmm1, %xmm0
    movsd  %xmm0, 96(%rsp)

    # W[3]
    movsd  24(%rsp), %xmm0
    mulsd  %xmm8, %xmm0
    movsd  64(%rsp), %xmm1
    mulsd  %xmm9, %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%r12), %xmm1
    movsd  24(%r11), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm11, %xmm1
    mulsd  %xmm10, %xmm1
    subsd  %xmm1, %xmm0
    movsd  %xmm0, 104(%rsp)

    # W[4]
    movsd  32(%rsp), %xmm0
    mulsd  %xmm8, %xmm0
    movsd  72(%rsp), %xmm1
    mulsd  %xmm9, %xmm1
    addsd  %xmm1, %xmm0
    movsd  32(%r12), %xmm1
    movsd  32(%r11), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm11, %xmm1
    mulsd  %xmm10, %xmm1
    subsd  %xmm1, %xmm0
    movsd  %xmm0, 112(%rsp)

    # Now compute final values
    movsd  80(%rsp), %xmm0       # W[0]
    maxsd  %xmm12, %xmm0         # rho' = max(W[0], smalldens)
    movsd  %xmm0, %xmm14         # rho'

    movsd  88(%rsp), %xmm1
    divsd  %xmm14, %xmm1
    movsd  %xmm1, %xmm15         # vx'

    movsd  96(%rsp), %xmm2
    divsd  %xmm14, %xmm2
    movsd  %xmm2, %xmm7          # vy' (use xmm7)

    movsd  104(%rsp), %xmm3
    divsd  %xmm14, %xmm3
    movsd  %xmm3, %xmm6          # vz' (use xmm6, but we need smalle later – we'll save smalle in stack)

    movsd  112(%rsp), %xmm4
    divsd  %xmm14, %xmm4
    maxsd  %xmm13, %xmm4         # E' = max(W[4]/rho', smalle)
    movsd  %xmm4, %xmm5          # E'

    # e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
    movsd  %xmm15, %xmm0
    mulsd  %xmm15, %xmm0         # vx'^2
    movsd  %xmm7, %xmm1
    mulsd  %xmm7, %xmm1          # vy'^2
    addsd  %xmm1, %xmm0
    movsd  %xmm6, %xmm1
    mulsd  %xmm6, %xmm1          # vz'^2
    addsd  %xmm1, %xmm0
    mulsd  .Lhalf(%rip), %xmm0   # 0.5 * sum
    movsd  %xmm5, %xmm1
    subsd  %xmm0, %xmm1          # E' - 0.5*sum
    maxsd  %xmm13, %xmm1         # max(..., smalle)

    # store to s[i]
    lea    (%rdx,%r9), %rax
    movsd  %xmm14, (%rax)
    movsd  %xmm15, 8(%rax)
    movsd  %xmm7, 16(%rax)
    movsd  %xmm6, 24(%rax)
    movsd  %xmm5, 32(%rax)
    movsd  %xmm1, 40(%rax)

    inc    %r8
    jmp    .Lloop

.Ldone:
    addq   $80, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .section .rodata
.Lhalf: .double 0.5
    .size spark_rkupdate, .-spark_rkupdate
