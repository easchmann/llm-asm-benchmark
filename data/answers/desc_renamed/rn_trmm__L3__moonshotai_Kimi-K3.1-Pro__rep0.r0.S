        .text
        .globl  tri_left_apply
        .type   tri_left_apply, @function
        .p2align 4

tri_left_apply:
        # Arguments:
        #   rdi  = X
        #   rsi  = cols
        #   rdx  = L
        #   xmm0 = factor
        #   rcx  = dim
        #
        # Process each column from top row to bottom row.  Output row i is
        #
        #   factor * (X[i] + sum L[k,i] * X[k], k = i+1 .. dim-1).
        #
        # Thus every input row needed by an iteration has not yet been
        # overwritten.  Within a column:
        #   r10 = address of X[i]
        #   r9  = address of L[i+1,i]
        #   r11 = dim-i, the number of rows still to be written

.Lcolumn_loop:
        movq    %rdi, %r10
        leaq    8(%rdx), %r9            # L[1,0]; never dereferenced if dim=1
        movq    %rcx, %r11

.Lrow_loop:
        vmovsd  (%r10), %xmm1           # diagonal contribution: 1 * X[i]
        leaq    -1(%r11), %rax          # number of strictly lower entries
        testq   %rax, %rax
        jz      .Lscale_row

        xorl    %r8d, %r8d              # offset from the first entry, in elements
        cmpq    $4, %rax
        jb      .Ldot_scalar

        vxorpd  %ymm3, %ymm3, %ymm3

.Ldot_vector:
        vmovupd 8(%r10,%r8,8), %ymm2    # four X entries
        vmovupd (%r9,%r8,8), %ymm4      # four strict-lower L entries
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3
        addq    $4, %r8
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Ldot_vector

        # Horizontally sum the four accumulated double-precision lanes.
        vextractf128 $1, %ymm3, %xmm2
        vaddpd  %xmm2, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1

        testq   %rax, %rax
        jz      .Lscale_row

.Ldot_scalar:
        vmovsd  8(%r10,%r8,8), %xmm2
        vmulsd  (%r9,%r8,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        incq    %r8
        decq    %rax
        jne     .Ldot_scalar

.Lscale_row:
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r10)

        addq    $8, %r10                # next row of X
        # L[i+2,i+1] - L[i+1,i] = dim+1 elements.
        leaq    8(%r9,%rcx,8), %r9
        decq    %r11
        jne     .Lrow_loop

        leaq    (%rdi,%rcx,8), %rdi     # next column of X
        decq    %rsi
        jne     .Lcolumn_loop

        vzeroupper
        ret

        .size   tri_left_apply, .-tri_left_apply
        .section .note.GNU-stack,"",@progbits
