# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i] for i in [0, n)
#
# System V entry state:
#   %rdi  = n                (>= 1)
#   %xmm0 = a                (low lane)
#   %rsi  = x
#   %rdx  = y
#
# Internal register usage:
#   %rcx  = element index i
#   %rax  = n & -4  (end of the 4-wide vector part)
#   %ymm0 = a broadcast to all four lanes (low lane still 'a' for scalar tail)
#   %ymm1 = temporary
#
# Only caller-saved registers are used, so nothing is saved on the stack.

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    # %rax = n rounded down to a multiple of 4
    movq    %rdi, %rax
    andq    $-4, %rax

    # %ymm0 = { a, a, a, a }
    vbroadcastsd %xmm0, %ymm0

    # --- vector part: process 4 doubles per iteration ---------------------
    xorq    %rcx, %rcx                   # i = 0
.Lvec_loop:
    cmpq    %rax, %rcx
    jae     .Lvec_done                   # while (i < n & -4)

    vmulpd  (%rsi,%rcx,8), %ymm0, %ymm1  # t = a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1  # t = t + y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)         # y[i..i+3] = t

    addq    $4, %rcx                     # i += 4
    jmp     .Lvec_loop
.Lvec_done:

    # --- scalar part: handle the remaining n mod 4 elements ---------------
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jae     .Ldone                       # while (i < n)

    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1  # t = a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1  # t = t + y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)         # y[i] = t

    incq    %rcx                         # i += 1
    jmp     .Lscalar_loop
.Ldone:

    vzeroupper
    ret

    .size   axpy, . - axpy
