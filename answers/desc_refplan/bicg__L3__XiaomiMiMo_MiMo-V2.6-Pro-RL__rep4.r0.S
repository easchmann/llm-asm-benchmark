        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        # System V arguments:
        #   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
        #   8(%rsp) = r   (7th argument on the stack)
        movq    8(%rsp), %r10                # r pointer
        movq    %rdi, %r11
        andq    $-4, %r11                    # r11 = m & -4 (vector limit)

        # ---------- zero the output array s[0..m-1] ----------
        xorl    %eax, %eax
        vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_vec:
        cmpq    %r11, %rax
        jge     .Lzero_scalar
        vmovupd %ymm0, (%rcx,%rax,8)         # s[j..j+3] = 0
        addq    $4, %rax
        jmp     .Lzero_vec

.Lzero_scalar:
        cmpq    %rdi, %rax
        jge     .Lrows_begin
        movq    $0, (%rcx,%rax,8)            # s[j] = 0.0
        incq    %rax
        jmp     .Lzero_scalar

        # ---------- process the n rows ----------
.Lrows_begin:
        testq   %rsi, %rsi
        jz      .Ldone                       # n >= 1 per spec, but be safe

.Lrow_loop:
        vxorpd      %ymm2, %ymm2, %ymm2      # dot product accumulator
        vbroadcastsd (%r10), %ymm3           # r[i]
        xorl        %eax, %eax               # j = 0

        # vector columns: j = 0, 4, 8, ... while j < m & -4
.Lcol_vec:
        cmpq    %r11, %rax
        jge     .Lcol_vec_done
        vmovupd (%rdx,%rax,8), %ymm4         # A[i][j..j+3]
        vmovupd (%r9,%rax,8), %ymm5          # p[j..j+3]
        vmulpd  %ymm5, %ymm4, %ymm5          # A * p
        vaddpd  %ymm5, %ymm2, %ymm2          # sum += A * p
        vmovupd (%rcx,%rax,8), %ymm5         # s[j..j+3]
        vmulpd  %ymm3, %ymm4, %ymm4          # A * r[i]
        vaddpd  %ymm5, %ymm4, %ymm4          # s += A * r[i]
        vmovupd %ymm4, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lcol_vec

.Lcol_vec_done:
        # horizontal reduction of ymm2 into xmm2[0]
        vextractf128 $1, %ymm2, %xmm5        # xmm5 = [a2, a3]
        vaddpd  %xmm5, %xmm2, %xmm2          # [a0+a2, a1+a3]
        vunpckhpd %xmm2, %xmm2, %xmm5        # xmm5[0] = a1+a3
        vaddsd  %xmm5, %xmm2, %xmm2          # total = a0+a1+a2+a3

        # scalar tail columns: j = (m & -4) ... m-1
.Lcol_scalar:
        cmpq    %rdi, %rax
        jge     .Lcol_done
        vmovsd  (%rdx,%rax,8), %xmm4         # A[i][j]
        vmulsd  (%r9,%rax,8), %xmm4, %xmm5   # A[i][j] * p[j]
        vaddsd  %xmm5, %xmm2, %xmm2          # sum += ...
        vmulsd  (%r10), %xmm4, %xmm4         # A[i][j] * r[i]
        vaddsd  (%rcx,%rax,8), %xmm4, %xmm4  # s[j] + ...
        vmovsd  %xmm4, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lcol_scalar

.Lcol_done:
        vmovsd  %xmm2, (%r8)                 # q[i] = sum
        addq    $8, %r8                      # q++
        addq    $8, %r10                     # r++
        leaq    (%rdx,%rdi,8), %rdx          # A += m  (next row)
        decq    %rsi                         # remaining rows
        jnz     .Lrow_loop

.Ldone:
        vzeroupper
        ret

        .size   bicg, .-bicg
