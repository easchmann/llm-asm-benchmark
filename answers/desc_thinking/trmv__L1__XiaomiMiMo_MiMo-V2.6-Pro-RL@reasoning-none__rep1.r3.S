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
    #
    # Note: we use an upper-triangular skewed address scheme.
    # For row i, define pointer p = &L[i][0] + i  (i.e. L + i*n + i).
    # Then L[i][j] is at p + (j - i), so for j = i, i-1, ... 0 we index
    # p, p-1, ..., p-i.  Combined with x[] indexed from 0 upward, this gives
    # a clean loop over k = 0..i where we use x[k] and L[i][i-k].

    xor     %r8, %r8                # i = 0

    .p2align 4
.Lrow_loop:
    cmp     %rdi, %r8
    jge     .Ldone

    # r10 = &L[i][i] = L + (i*n + i)*8
    mov     %r8, %rax
    imul    %rdi, %rax
    add     %r8, %rax
    lea     (%rsi, %rax, 8), %r10

    # r10 currently points at L[i][i]. We want a pointer that lets us
    # index x[k] at (%rdx,%r9,8) and L[i][i-k] at (%r10,%r9,8) with 8-byte
    # scaling -- but that would be wrong sign. Instead, restructure: we
    # walk k = 0..i forward over x[], and we need L[i][k] straightforwardly.
    # So just go back to the straightforward approach: row base &L[i][0].
    # (This comment block is retained for clarity of reasoning.)

    # Actually use the simple row-major pointer and straightforward indexing.

    # r10 = &L[i][0]  (offset i*n)
    mov     %r8, %rax
    imul    %rdi, %rax
    lea     (%rsi, %rax, 8), %r10

    # 4-lane double accumulator for the row dot product.
    vpxor   %ymm4, %ymm4, %ymm4

    xor     %r9, %r9                # j = 0

    # length = i + 1
    mov     %r8, %r11
    inc     %r11                    # r11 = i + 1

    # int64 quot = len >> 2 (number of full 4-element chunks in row i)
    mov     %r11, %rax
    shr     $2, %rax
    jz      .Lscalar_loop

    .p2align 4
.Lsimd_loop:
    vmovupd     (%r10, %r9, 8), %ymm5
    vfmadd231pd (%rdx, %r9, 8), %ymm5, %ymm4
    add     $4, %r9
    dec     %rax
    jnz     .Lsimd_loop

.Lscalar_loop:
    cmp     %r11, %r9
    jge     .Lreduce

    vmovsd      (%r10, %r9, 8), %xmm5
    vfmadd231sd (%rdx, %r9, 8), %xmm5, %xmm4
    inc     %r9
    jmp     .Lscalar_loop

.Lreduce:
    vextractf128 $1, %ymm4, %xmm5   # xmm5 = high 128 of ymm4
    vaddpd   %xmm5, %xmm4, %xmm4    # xmm4 = [p0+p2, p1+p3]
    vpermilpd $1, %xmm4, %xmm5      # swap halves: [p1+p3, p0+p2]
    vaddsd   %xmm5, %xmm4, %xmm4    # xmm4[0] = total

    vmovsd   %xmm4, (%rcx, %r8, 8)  # y[i] = result

    inc     %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
