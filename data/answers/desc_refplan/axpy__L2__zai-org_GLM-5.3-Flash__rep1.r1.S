# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i]
#
# System V AMD64:
#   rdi  = n
#   xmm0 = a (low lane)
#   rsi  = x
#   rdx  = y
#
# Internal:
#   rax  = n & -4  (end of the 4-wide vector part)
#   rcx  = element index i
#   ymm0 = a broadcast to all 4 lanes (low lane still == a)
#   ymm1/ymm2 = vector temporaries
#   xmm1/xmm2 = scalar temporaries
#
# Only caller-saved registers are used, so nothing is saved on the stack.

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # rax = n rounded down to a multiple of 4
    mov     %rdi, %rax
    and     $-4, %rax

    # broadcast scalar a into all four lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # ---- vector loop: i from 0 to rax step 4 (pre-tested) ----
    xor     %ecx, %ecx
.Lvec:
    cmp     %rax, %rcx
    jae     .Lscalar
    vmovupd (%rsi,%rcx,8), %ymm1              # ymm1 = x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1               # ymm1 = a * x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2              # ymm2 = y[i..i+3]
    vaddpd  %ymm2, %ymm1, %ymm1               # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)              # y[i..i+3] = result
    add     $4, %rcx
    jmp     .Lvec

    # ---- scalar loop: i from rax to n step 1 (pre-tested) ----
.Lscalar:
    cmp     %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1              # xmm1 = x[i]
    vmulsd  %xmm0, %xmm1, %xmm1               # xmm1 = a * x[i]
    vmovsd  (%rdx,%rcx,8), %xmm2              # xmm2 = y[i]
    vaddsd  %xmm2, %xmm1, %xmm1               # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)              # y[i] = result
    inc     %rcx
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
