        .file   "mm2.S"
        .text

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# SysV AMD64 register map:
#   rdi = ni   rsi = nj   rdx = nk   rcx = nl
#   xmm0 = alpha   xmm1 = beta
#   r8 = tmp   r9 = A
#   16(%rbp) = B   24(%rbp) = C   32(%rbp) = D   (after frame setup)
#
# Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
# Phase 2: D[i][j]   = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
#
# Both phases use a rank-1 (outer-product) inner loop over k with 4
# ymm accumulators, computing 16 columns at a time, then 4, then 1.

        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $128, %rsp

        # ---- save arguments into stack slots ----
        mov     %rdi, -48(%rbp)             # ni
        mov     %rsi, -56(%rbp)             # nj
        mov     %rdx, -64(%rbp)             # nk
        mov     %rcx, -72(%rbp)             # nl
        mov     %r8,  -80(%rbp)             # tmp
        mov     %r9,  -88(%rbp)             # A
        mov     16(%rbp), %rax
        mov     %rax, -96(%rbp)             # B
        mov     24(%rbp), %rax
        mov     %rax, -104(%rbp)            # C
        mov     32(%rbp), %rax
        mov     %rax, -112(%rbp)            # D
        movsd   %xmm0, -120(%rbp)           # alpha
        movsd   %xmm1, -128(%rbp)           # beta

        mov     %rsi, %rax
        shl     $3, %rax
        mov     %rax, -136(%rbp)            # B row stride = nj*8
        mov     %rcx, %rax
        shl     $3, %rax
        mov     %rax, -144(%rbp)            # C row stride = nl*8

        # =========================================================
        # Phase 1:  tmp = alpha * (A * B)
        # =========================================================
        mov     -48(%rbp), %r15             # i counter
        mov     -88(%rbp), %r12             # row pointer into A
        mov     -80(%rbp), %rbx             # row pointer into tmp

        .p2align 4
P1_i:
        mov     -56(%rbp), %rdx             # columns left in this row
        xor     %ecx, %ecx                  # byte offset into the row

        .p2align 4
P1_j:
        cmp     $16, %rdx
        jb      P1_tail16

        # ----- 16 columns at a time -----
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        mov     %r12, %r8                   # Aptr = A[i][0]
        mov     -96(%rbp), %r9
        add     %rcx, %r9                   # Bptr = B[0][j]
        mov     -64(%rbp), %r10             # k counter = nk
        mov     -136(%rbp), %r11            # B row stride
P1_k16:
        vbroadcastsd (%r8), %ymm4           # a = A[i][k]
        add     $8, %r8
        vmovupd (%r9), %ymm5
        vmovupd 32(%r9), %ymm6
        vmovupd 64(%r9), %ymm7
        vmovupd 96(%r9), %ymm8
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vmulpd  %ymm4, %ymm7, %ymm7
        vmulpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        add     %r11, %r9
        dec     %r10
        jnz     P1_k16

        vbroadcastsd -120(%rbp), %ymm4      # alpha
        vmulpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm1, %ymm1
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm0, (%rbx,%rcx)
        vmovupd %ymm1, 32(%rbx,%rcx)
        vmovupd %ymm2, 64(%rbx,%rcx)
        vmovupd %ymm3, 96(%rbx,%rcx)
        add     $128, %rcx
        sub     $16, %rdx
        jmp     P1_j

P1_tail16:
        cmp     $4, %rdx
        jb      P1_scalar

        # ----- 4 columns at a time -----
        vxorpd  %ymm0, %ymm0, %ymm0
        mov     %r12, %r8
        mov     -96(%rbp), %r9
        add     %rcx, %r9
        mov     -64(%rbp), %r10
        mov     -136(%rbp), %r11
P1_k4:
        vbroadcastsd (%r8), %ymm4
        add     $8, %r8
        vmovupd (%r9), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        add     %r11, %r9
        dec     %r10
        jnz     P1_k4
        vbroadcastsd -120(%rbp), %ymm4
        vmulpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rbx,%rcx)
        add     $32, %rcx
        sub     $4, %rdx
        jmp     P1_j

P1_scalar:
        test    %rdx, %rdx
        jz      P1_i_next

        # ----- remaining columns, one at a time -----
        mov     %r12, %r8
        mov     -96(%rbp), %r9
        add     %rcx, %r9
        mov     -64(%rbp), %r10
        mov     -136(%rbp), %r11
        vxorpd  %xmm0, %xmm0, %xmm0
P1_k1:
        vmovsd  (%r8), %xmm5
        add     $8, %r8
        vmovsd  (%r9), %xmm6
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        add     %r11, %r9
        dec     %r10
        jnz     P1_k1
        vmovsd  -120(%rbp), %xmm4
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx,%rcx)
        add     $8, %rcx
        dec     %rdx
        jmp     P1_scalar

P1_i_next:
        mov     -64(%rbp), %rax
        shl     $3, %rax
        add     %rax, %r12                  # next row of A
        mov     -56(%rbp), %rax
        shl     $3, %rax
        add     %rax, %rbx                  # next row of tmp
        dec     %r15
        jnz     P1_i

        # =========================================================
        # Phase 2:  D = beta * D + tmp * C
        # =========================================================
        mov     -48(%rbp), %r15             # i counter
        mov     -80(%rbp), %rbx             # row pointer into tmp
        mov     -112(%rbp), %r12            # row pointer into D
        mov     -104(%rbp), %r13            # base of C

        .p2align 4
P2_i:
        mov     -72(%rbp), %rdx             # columns left in D row (nl)
        xor     %ecx, %ecx

        .p2align 4
P2_j:
        cmp     $16, %rdx
        jb      P2_tail16

        # ----- 16 columns at a time -----
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        mov     %rbx, %r8                   # Tptr = tmp[i][0]
        mov     %r13, %r9
        add     %rcx, %r9                   # Cptr = C[0][j]
        mov     -56(%rbp), %r10             # k counter = nj
        mov     -144(%rbp), %r11            # C row stride
P2_k16:
        vbroadcastsd (%r8), %ymm4           # t = tmp[i][k]
        add     $8, %r8
        vmovupd (%r9), %ymm5
        vmovupd 32(%r9), %ymm6
        vmovupd 64(%r9), %ymm7
        vmovupd 96(%r9), %ymm8
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vmulpd  %ymm4, %ymm7, %ymm7
        vmulpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        add     %r11, %r9
        dec     %r10
        jnz     P2_k16

        # D = beta * D + acc
        vbroadcastsd -128(%rbp), %ymm4      # beta
        vmovupd (%r12,%rcx), %ymm5
        vmovupd 32(%r12,%rcx), %ymm6
        vmovupd 64(%r12,%rcx), %ymm7
        vmovupd 96(%r12,%rcx), %ymm8
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vmulpd  %ymm4, %ymm7, %ymm7
        vmulpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        vmovupd %ymm0, (%r12,%rcx)
        vmovupd %ymm1, 32(%r12,%rcx)
        vmovupd %ymm2, 64(%r12,%rcx)
        vmovupd %ymm3, 96(%r12,%rcx)
        add     $128, %rcx
        sub     $16, %rdx
        jmp     P2_j

P2_tail16:
        cmp     $4, %rdx
        jb      P2_scalar

        # ----- 4 columns at a time -----
        vxorpd  %ymm0, %ymm0, %ymm0
        mov     %rbx, %r8
        mov     %r13, %r9
        add     %rcx, %r9
        mov     -56(%rbp), %r10
        mov     -144(%rbp), %r11
P2_k4:
        vbroadcastsd (%r8), %ymm4
        add     $8, %r8
        vmovupd (%r9), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        add     %r11, %r9
        dec     %r10
        jnz     P2_k4
        vbroadcastsd -128(%rbp), %ymm4
        vmovupd (%r12,%rcx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rcx)
        add     $32, %rcx
        sub     $4, %rdx
        jmp     P2_j

P2_scalar:
        test    %rdx, %rdx
        jz      P2_i_next

        # ----- remaining columns, one at a time -----
        mov     %rbx, %r8
        mov     %r13, %r9
        add     %rcx, %r9
        mov     -56(%rbp), %r10
        mov     -144(%rbp), %r11
        vxorpd  %xmm0, %xmm0, %xmm0
P2_k1:
        vmovsd  (%r8), %xmm5
        add     $8, %r8
        vmovsd  (%r9), %xmm6
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        add     %r11, %r9
        dec     %r10
        jnz     P2_k1
        vmovsd  (%r12,%rcx), %xmm5
        vmovsd  -128(%rbp), %xmm4
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%rcx)
        add     $8, %rcx
        dec     %rdx
        jmp     P2_scalar

P2_i_next:
        mov     -56(%rbp), %rax
        shl     $3, %rax
        add     %rax, %rbx                  # next row of tmp
        mov     -72(%rbp), %rax
        shl     $3, %rax
        add     %rax, %r12                  # next row of D
        dec     %r15
        jnz     P2_i

        # ---- epilogue ----
        vzeroupper
        add     $128, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
