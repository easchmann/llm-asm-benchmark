# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i]
# Arguments (System V x86-64):
#   n  -> rdi
#   a  -> xmm0
#   x  -> rsi
#   y  -> rdx

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Broadcast scalar multiplier into all lanes of a ymm register.
    vbroadcastsd %xmm0, %ymm3

    # rax = remaining element count
    movq %rdi, %rax

.Lloop4:
    # Process 4 doubles (32 bytes) at a time with AVX.
    cmpq $4, %rax
    jl .Ltail

    vmovupd (%rsi), %ymm0          # load x[i .. i+3]
    vmovupd (%rdx), %ymm1          # load y[i .. i+3]
    vmulpd  %ymm0, %ymm3, %ymm2    # a * x[i .. i+3]
    vaddpd  %ymm1, %ymm2, %ymm2    # + y[i .. i+3]
    vmovupd %ymm2, (%rdx)          # store result back into y

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rax
    jmp .Lloop4

.Ltail:
    # Handle remaining 0..3 doubles one at a time with scalar SSE/AVX ops.
    testq %rax, %rax
    jle .Ldone

    vmovsd (%rsi), %xmm0           # load x[i]
    vmovsd (%rdx), %xmm1           # load y[i]
    vmulsd %xmm0, %xmm3, %xmm0     # a * x[i]
    vaddsd %xmm1, %xmm0, %xmm0     # + y[i]
    vmovsd %xmm0, (%rdx)           # store result back into y

    addq $8, %rsi
    addq $8, %rdx
    subq $1, %rax
    jmp .Ltail

.Ldone:
    vzeroupper
    ret
.Lsize:
    .size axpy, .-axpy
