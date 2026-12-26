# void axpy(long n, double a, const double *x, double *y)
# y[i] += a * x[i] for i = 0..n-1
# GNU assembler, AT&T syntax, System V AMD64

    .text
    .globl axpy
axpy:
    # rdi = n
    # xmm0 = a
    # rsi = x
    # rdx = y

    # rax = n & -4  (end index for the vector part)
    mov     rax, rdi
    and     rax, -4

    # ymm0 = broadcast a to all 4 lanes (low lane still holds a)
    vbroadcastsd    ymm0, xmm0

    # ---- vector loop: 4 doubles per iteration ----
    # i in rcx, while i < rax
    xor     rcx, rcx
.Lvec_loop:
    cmp     rcx, rax
    jae     .Lscalar_start

    vmulpd  ymm1, ymm0, [rsi + 8*rcx]
    vaddpd  ymm1, ymm1, [rdx + 8*rcx]
    vmovupd [rdx + 8*rcx], ymm1

    add     rcx, 4
    jmp     .Lvec_loop

.Lscalar_start:
    # optionally clear the upper halves before going to scalar xmm code
    vzeroupper

    # ---- scalar loop: handle the last n & 3 elements ----
    # i in rax, while i < n (rdi)
    mov     rax, rcx
.Lscalar_loop:
    cmp     rax, rdi
    jae     .Ldone

    vmulsd  xmm1, xmm0, [rsi + 8*rax]
    vaddsd  xmm1, xmm1, [rdx + 8*rax]
    vmovsd  [rdx + 8*rax], xmm1

    add     rax, 1
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
