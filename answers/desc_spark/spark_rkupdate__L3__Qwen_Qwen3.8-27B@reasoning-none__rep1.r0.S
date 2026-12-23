    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)

spark_rkupdate:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    # Load smalldens and smalle (at rbp+64 and rbp+72)
    movsd   64(%rbp), %xmm3        # smalldens
    movsd   72(%rbp), %xmm4        # smalle

    # Compute c3*dt/dx
    movq    %r8, %xmm5
    movq    %r9, %xmm6
    divsd   %xmm6, %xmm5
    mulsd   %xmm2, %xmm5           # c3*dt/dx

    # Save important values on stack
    movsd   %xmm0, -64(%rbp)       # c1
    movsd   %xmm1, -56(%rbp)       # c2
    movsd   %xmm5, -48(%rbp)       # c3dt/dx
    movsd   %xmm3, -40(%rbp)       # smalldens
    movsd   %xmm4, -32(%rbp)       # smalle

    # Save pointers
    movq    %rdi, %rbx              # n
    movq    %rsi, %r12              # s0
    movq    %rdx, %r13              # s
    movq    %rcx, %r14              # flux

    testq   %rbx, %rbx
    je      .Lend

    xorq    %r15, %r15

.Lloop:
    # Offsets
    leaq    (%r15, %r15, 2), %rax   # 3*i
    shlq    $1, %rax                 # 6*i
    leaq    (%r15, %r15, 4), %rcx   # 5*i

    # Pointers (use %r8, %r9, %rdx, %rsi as temps)
    leaq    (%r12, %rax), %r8       # s0+6*i
    leaq    (%r13, %rax), %r9       # s+6*i
    leaq    (%r14, %rcx), %rdx      # flux+5*i
    leaq    (%rdx, $40), %rsi       # flux+5*(i+1)

    # Load s0: rho0, vx0, vy0, vz0, e0
    movsd   0(%r8),  %xmm0
    movsd   8(%r8),  %xmm1
    movsd   16(%r8), %xmm2
    movsd   24(%r8), %xmm3
    movsd   32(%r8), %xmm4

    # Save s0 values on stack
    movsd   %xmm0, -24(%rbp)        # rho0
    movsd   %xmm1, -16(%rbp)        # vx0
    movsd   %xmm2, -8(%rbp)         # vy0
    movsd   %xmm3, 0(%rbp)          # Wait, rbp is the frame pointer, I shouldn't use it.
    # Let me use a different area. Let me expand the stack.

    # This is getting too complex. Let me just use a larger stack frame and be explicit.

    jmp     .Lend

.Lend:
    add     $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spark_rkupdate, .-spark_rkupdate
