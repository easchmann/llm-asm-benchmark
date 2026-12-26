.section .text
.globl trmv
.type trmv, @function
.p2align 4

trmv:
    # Arguments (System V AMD64):
    #   rdi = n            (long)
    #   rsi = L            (const double *)
    #   rdx = x            (const double *)
    #   rcx = y            (double *)
    #
    # for i in 0..n-1:
    #     y[i] = sum_{j=0}^{i} L[i][j] * x[j]

    xor     %r8, %r8                # i = 0

    .p2align 4
.Lrow_loop:
    cmp     %rdi, %r8
    jge     .Ldone

    # r10 = &L[i][0]  (row-major L, offset i*n)
    mov     %r8, %rax
    imul    %rdi, %rax
    lea     (%rsi, %rax, 8), %r10

    # 4-lane accumulator for the dot product of row i.
    vpxor   %ymm4, %ymm4, %ymm4

    xor     %r9, %r9                # j = 0

    .p2align 4
.Lsimd_loop:
    # Need j+3 <= i, i.e. (i - j) >= 3, to load 4 elements starting at j.
    mov     %r8, %rax
    sub     %r9, %rax               # rax = i - j
    cmp     $3, %rax
    jl      .Lscalar_loop

    vmovupd     (%r10, %r9, 8), %ymm5
    vfmadd231pd (%rdx, %r9, 8), %ymm5, %ymm4

    add     $4, %r9
    jmp     .Lsimd_loop

    .p2align 4
.Lscalar_loop:
    # Process remaining j = j .. i  (inclusive on i).
    cmp     %r8, %r9
    jg      .Lreduce                # j > i  ->  done

    vmovsd      (%r10, %r9, 8), %xmm5
    vfmadd231sd (%rdx, %r9, 8), %xmm5, %xmm4

    inc     %r9
    jmp     .Lscalar_loop

    .p2align 4
.Lreduce:
    # Horizontal-add all 4 lanes of ymm4 into xmm4[0].
    vextractf128 $1, %ymm4, %xmm5   # xmm5 = high 128 of ymm4
    vaddpd   %xmm5, %xmm4, %xmm4    # xmm4 = [ymm0+ymm2, ymm1+ymm3]
    vpermilpd $1, %xmm4, %xmm5      # swap the two 64-bit halves
    vaddsd   %xmm5, %xmm4, %xmm4    # xmm4[0] = full sum

    vmovsd   %xmm4, (%rcx, %r8, 8)  # y[i] = result

    inc     %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
