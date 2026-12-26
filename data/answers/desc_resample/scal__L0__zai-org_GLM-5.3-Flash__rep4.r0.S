    .text
    .globl  scal
    .type   scal, @function

# void scal(long n, double a, double *x)
# System V AMD64: rdi = n, xmm0 = a, rsi = x
# Computes: x[i] = a * x[i] for i in [0, n)

scal:
    # Broadcast a into all lanes: ymm1/xmm1 = [a, a, a, a] / [a, a]
    vbroadcastsd    %xmm0, %ymm1            # AVX2: broadcast scalar

    movq            %rdi, %rax              # rax = remaining count

.Lloop4:                                    # process 4 doubles per iteration
    cmpq            $4, %rax
    jb              .Ltail2
    vmovupd         (%rsi), %ymm0
    vmulpd          %ymm1, %ymm0, %ymm0
    vmovupd         %ymm0, (%rsi)
    addq            $32, %rsi
    subq            $4, %rax
    jmp             .Lloop4

.Ltail2:                                    # process 2 doubles
    cmpq            $2, %rax
    jb              .Ltail1
    vmovupd         (%rsi), %xmm0
    vmulpd          %xmm1, %xmm0, %xmm0
    vmovupd         %xmm0, (%rsi)
    addq            $16, %rsi
    subq            $2, %rax

.Ltail1:                                    # process 1 double
    testq           %rax, %rax
    jz              .Ldone
    vmovsd          (%rsi), %xmm0
    vmulsd          %xmm1, %xmm0, %xmm0
    vmovsd          %xmm0, (%rsi)

.Ldone:
    vzeroupper                              # clear upper YMM bits before returning
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
