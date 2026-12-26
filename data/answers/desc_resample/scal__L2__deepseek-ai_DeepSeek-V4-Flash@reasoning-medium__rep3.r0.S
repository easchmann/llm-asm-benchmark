.text
.globl scal
.type scal, @function
scal:
    # n in %rdi, a in %xmm0, x in %rsi
    # Save a to the red zone for later broadcasts
    movsd %xmm0, -8(%rsp)

    # Broadcast a to all 4 double slots of ymm1
    vbroadcastsd -8(%rsp), %ymm1

    # Process groups of 4 doubles using AVX
    movq %rdi, %rcx               # rcx = n
    shrq $2, %rcx                 # rcx = n / 4
    je .Lno4                      # if no full 4-double groups, skip
.Lloop4:
    vmovupd (%rsi), %ymm2          # load 4 doubles (unaligned)
    vmulpd %ymm2, %ymm1, %ymm2    # multiply by a
    vmovupd %ymm2, (%rsi)          # store result
    addq $32, %rsi
    decq %rcx
    jnz .Lloop4
.Lno4:

    # Handle remaining 0..3 elements
    movq %rdi, %rcx
    andq $3, %rcx                  # rcx = n % 4

    # Process 2 doubles using SSE if possible
    cmpq $2, %rcx
    jl .Lno2
    vmovddup -8(%rsp), %xmm0       # xmm0 = {a, a}
    vmovupd (%rsi), %xmm2
    vmulpd %xmm2, %xmm0, %xmm2
    vmovupd %xmm2, (%rsi)
    addq $16, %rsi
    subq $2, %rcx
.Lno2:

    # Process the last element (if any) with scalar instructions
    testq %rcx, %rcx
    jz .Ldone
    movsd -8(%rsp), %xmm0          # reload a
    movsd (%rsi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi)
.Ldone:

    vzeroupper                      # avoid AVX->SSE transition penalty
    ret
.size scal, .-scal
.section .note.GNU-stack,"",@progbits
