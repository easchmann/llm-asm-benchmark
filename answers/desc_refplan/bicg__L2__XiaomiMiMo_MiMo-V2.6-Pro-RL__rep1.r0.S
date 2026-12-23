        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        # Arguments (System V): rdi = m, rsi = n, rdx = A, rcx = s,
        #                       r8 = q, r9 = p, 8(%rsp) = r
        # A is n x m, row-major: A[i][j] at (%rdx + 8*(i*m + j)).

        movq    8(%rsp), %r10           # r pointer, advances one element per row

        movq    %rdi, %r11              # r11 = m & -4  (length of vector part)
        andq    $-4, %r11

        # ---------------------------------------------------------------
        # 1) s is output-only and undefined on entry: zero it first.
        # ---------------------------------------------------------------
        xorl    %eax, %eax
        vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_vec:
        cmpq    %r11, %rax
        jge     .Lzero_scalar
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lzero_vec

.Lzero_scalar:
        cmpq    %rdi, %rax
        jge     .Lrows
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzero_scalar

        # ---------------------------------------------------------------
        # 2) Main loop over the n rows of A.
        # ---------------------------------------------------------------
        .p2align 4
.Lrows:
        vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = dot accumulator for q[i]
        vbroadcastsd (%r10), %ymm3      # ymm3 = r[i] in every lane
        xorl    %eax, %eax

        .p2align 4
.Lvec:
        cmpq    %r11, %rax
        jge     .Lvec_done

        vmovupd (%rdx,%rax,8), %ymm4    # A[i][j..j+3]
        vmovupd (%r9,%rax,8), %ymm5     # p[j..j+3]
        vmulpd  %ymm4, %ymm5, %ymm5     # A * p
        vaddpd  %ymm5, %ymm2, %ymm2     # accumulate into ymm2

        vmulpd  %ymm3, %ymm4, %ymm5     # A * r[i]
        vaddpd  (%rcx,%rax,8), %ymm5, %ymm5   # + s[j..j+3]
        vmovupd %ymm5, (%rcx,%rax,8)    # s[j..j+3] = ...

        addq    $4, %rax
        jmp     .Lvec

.Lvec_done:
        # Reduce the four partial sums in ymm2 to a scalar in xmm2[0].
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2     # (v0+v2, v1+v3)
        vhaddpd %xmm2, %xmm2, %xmm2     # (v0+v1+v2+v3, ...)

        # Tail columns: j = r11 .. m-1
        .p2align 4
.Lscalar:
        cmpq    %rdi, %rax
        jge     .Lscalar_done

        vmovsd  (%rdx,%rax,8), %xmm4    # A[i][j]
        vmovsd  (%r9,%rax,8), %xmm5     # p[j]
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2     # q accumulator

        vmulsd  %xmm3, %xmm4, %xmm5     # A[i][j] * r[i]
        vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%rcx,%rax,8)    # s[j] += ...

        incq    %rax
        jmp     .Lscalar

.Lscalar_done:
        vmovsd  %xmm2, (%r8)            # q[i] = row dot p

        leaq    (%rdx,%rdi,8), %rdx     # next row of A (skip m doubles)
        addq    $8, %r8                 # next q element
        addq    $8, %r10                # next r element
        decq    %rsi
        jnz     .Lrows

        vzeroupper
        xorl    %eax, %eax
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
