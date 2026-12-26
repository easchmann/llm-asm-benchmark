# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i] for i in [0, n)
#
# System V entry state:
#   rdi  = n                (>= 1)
#   xmm0 = a                (low lane)
#   rsi  = x
#   rdx  = y
#
# Internal register usage:
#   rcx  = element index i
#   rax  = n & -4  (end of the 4-wide vector part)
#   ymm0 = a broadcast to all four lanes (low lane still 'a' for scalar tail)
#   ymm1 = temporary

    .text
    .globl axpy
    .type   axpy, @function
axpy:
    # rax = n rounded down to a multiple of 4
    mov     rax, rdi
    and     rax, -4

    # ymm0 = { a, a, a, a }
    vbroadcastsd ymm0, xmm0

    # --- vector part: process 4 doubles per iteration ---------------------
    xor     rcx, rcx                 # i = 0
.Lvec_loop:
    cmp     rcx, rax
    jae     .Lvec_done               # while (i < n & -4)

    vmulpd  ymm1, ymm0, [rsi+rcx*8]  # t = a * x[i..i+3]
    vaddpd  ymm1, ymm1, [rdx+rcx*8]  # t = t + y[i..i+3]
    vmovupd [rdx+rcx*8], ymm1        # y[i..i+3] = t

    add     rcx, 4                   # i += 4
    jmp     .Lvec_loop
.Lvec_done:

    # --- scalar part: handle the remaining n mod 4 elements ---------------
.Lscalar_loop:
    cmp     rcx, rdi
    jae     .Ldone                   # while (i < n)

    vmulsd  xmm1, xmm0, [rsi+rcx*8]  # t = a * x[i]
    vaddsd  xmm1, xmm1, [rdx+rcx*8]  # t = t + y[i]
    vmovsd  [rdx+rcx*8], xmm1        # y[i] = t

    inc     rcx                      # i += 1
    jmp     .Lscalar_loop
.Ldone:

    vzeroupper
    ret

    .size   axpy, . - axpy
