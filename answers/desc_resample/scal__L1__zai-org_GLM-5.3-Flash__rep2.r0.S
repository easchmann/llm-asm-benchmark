# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi

    .text
    .globl scal
    .type scal, @function
scal:
    # nothing to do if n <= 0
    testq %rdi, %rdi
    jz .Ldone

    # broadcast a into all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # scalar loop until x pointer is 32-byte aligned (or n runs out)
.Lalign:
    testb $31, %sil
    jz .Lvector_entry       # aligned: go to the vectorized main loop
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rsi
    decq %rdi
    jnz .Lalign
    jmp  .Ldone             # ran out of elements during alignment

.Lvector_entry:
    # rcx = number of full 4-element vectors, edi = remainder count
    movq  %rdi, %rcx
    shrq  $2, %rcx
    andl  $3, %edi

.Lvector:
    vmulpd (%rsi), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)
    addq $32, %rsi
    decq %rcx
    jnz .Lvector

    # scalar tail for the remaining 1-3 elements
.Ltail:
    testl %edi, %edi
    jz .Ldone
.Ltail_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rsi
    decl %edi
    jnz .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
