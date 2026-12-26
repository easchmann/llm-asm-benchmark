# ============================================================================
# mm2.S -- D = alpha*A*B*C + beta*D  (tmp used as scratch: tmp = alpha*A*B)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Uses AVX / AVX2 (no AVX-512). Leaf function: no calls.
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Integer/pointer args: ni=%rdi nj=%rsi nk=%rdx nl=%rcx tmp=%r8 A=%r9
#                       B=8(%rsp) C=16(%rsp) D=24(%rsp) at entry
# Float args:           alpha=%xmm0 beta=%xmm1
#
# FIX: alpha and beta are broadcast into ymm4/ymm5 immediately after entry,
# BEFORE the scratch macros clobber %xmm0/%xmm1. (Previously beta was
# broadcast at the start of Phase 2 -- by then xmm1 had been destroyed by
# the Phase-1 multiply loops, corrupting the beta scaling of D.)
# ============================================================================

        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 4
mm2:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # After 6 pushes (=48 bytes) the stack args moved +48:
        # B = 56(%rsp), C = 64(%rsp), D = 72(%rsp)
        mov     56(%rsp), %r10          # %r10 = B
        mov     %rdi, %r13              # save ni for phase 2
        vbroadcastsd %xmm0, %ymm4       # ymm4 = alpha (do it now; xmm0 dies later)
        vbroadcastsd %xmm1, %ymm5       # ymm5 = beta  (do it now; xmm1 dies later)

/* ================== Phase 1: tmp = alpha * (A*B) ================== */
        mov     %r9, %r14               # %r14 = A row pointer  =(advance nk each row)
        mov     %r8, %r15               # %r15 = tmp row pointer =(advance nj each row)

.Lp1_row:
        # ---- zero current tmp row (nj doubles) ----
        vxorpd  %ymm3, %ymm3, %ymm3
        mov     %rsi, %rax
        mov     %r15, %r12
.Lz4:
        cmp     $4, %rax
        jb      .Lzt
        vmovupd %ymm3, (%r12)
        add     $32, %r12
        sub     $4, %rax
        jmp     .Lz4
.Lzt:
        test    %rax, %rax
        jz      .Lzd
.Lz1:
        movq    $0, (%r12)
        add     $8, %r12
        dec     %rax
        jnz     .Lz1
.Lzd:
        # ---- tmp_row += A[i][k] * B[k][:]   for k = 0 .. nk-1 ----
        mov     %rdx, %r11              # k = nk
        mov     %r14, %rbx              # walks A row (8 bytes / k)
        mov     %r10, %rbp              # walks B row by row (8*nj / k)
.Lp1_k:
        vbroadcastsd (%rbx), %ymm0      # A[i][k] in all lanes
        add     $8, %rbx
        mov     %rsi, %rax
        mov     %r15, %r12
.Lj4:
        cmp     $4, %rax
        jb      .Ljt
        vmovupd (%rbp), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1     # ymm1 = Aik * B[k][j..j+3]
        vaddpd  (%r12), %ymm1, %ymm1    #       += tmp[j..j+3]
        vmovupd %ymm1, (%r12)
        add     $32, %r12
        add     $32, %rbp
        sub     $4, %rax
        jmp     .Lj4
.Ljt:
        test    %rax, %rax
        jz      .Ljd
.Lj1:
        vmovsd  (%rbp), %xmm2
        vmulsd  %xmm2, %xmm0, %xmm2     # Aik * B[k][j]
        vaddsd  (%r12), %xmm2, %xmm2
        vmovsd  %xmm2, (%r12)
        add     $8, %r12
        add     $8, %rbp
        dec     %rax
        jnz     .Lj1
.Ljd:
        dec     %r11
        jnz     .Lp1_k
        mov     %rbx, %r14              # A advanced by exactly nk doubles

        # ---- tmp_row *= alpha ----
        mov     %rsi, %rax
        mov     %r15, %r12
.La4:
        cmp     $4, %rax
        jb      .Lat
        vmovupd (%r12), %ymm1
        vmulpd  %ymm1, %ymm4, %ymm1     # ymm1 = alpha * tmp[j..j+3]
        vmovupd %ymm1, (%r12)
        add     $32, %r12
        sub     $4, %rax
        jmp     .La4
.Lat:
        test    %rax, %rax
        jz      .Lad
.La1:
        vmovsd  (%r12), %xmm2
        vmulsd  %xmm2, %xmm4, %xmm2
        vmovsd  %xmm2, (%r12)
        add     $8, %r12
        dec     %rax
        jnz     .La1
.Lad:
        lea     (%r15, %rsi, 8), %r15   # next tmp row
        dec     %rdi
        jnz     .Lp1_row

/* ================== Phase 2: D = beta*D + tmp*C ================== */
        mov     64(%rsp), %r11          # %r11 = C
        mov     72(%rsp), %r10          # %r10 = D
        mov     %r8, %r15               # restart tmp row pointer
        mov     %r13, %rdi              # rows = ni
.Lp2_row:
        # ---- D_row *= beta (in place) ----
        mov     %rcx, %rax
        mov     %r10, %r12
.Lb4:
        cmp     $4, %rax
        jb      .Lbt
        vmovupd (%r12), %ymm1
        vmulpd  %ymm1, %ymm5, %ymm1     # ymm1 = beta * D[l..l+3]
        vmovupd %ymm1, (%r12)
        add     $32, %r12
        sub     $4, %rax
        jmp     .Lb4
.Lbt:
        test    %rax, %rax
        jz      .Lbd
.Lb1:
        vmovsd  (%r12), %xmm2
        vmulsd  %xmm2, %xmm5, %xmm2     # beta * D[l]
        vmovsd  %xmm2, (%r12)
        add     $8, %r12
        dec     %rax
        jnz     .Lb1
.Lbd:
        # ---- D_row += tmp[i][j] * C[j][:]   for j = 0 .. nj-1 ----
        mov     %rsi, %rax              # j = nj
        mov     %r15, %rbx              # walks tmp row (8 bytes / j)
        mov     %r11, %rbp              # walks C row by row (8*nl / j)
.Lp2_j:
        vbroadcastsd (%rbx), %ymm0      # tmp[i][j] in all lanes
        add     $8, %rbx
        mov     %rcx, %rdx
        mov     %r10, %r12
.Lc4:
        cmp     $4, %rdx
        jb      .Lct
        vmovupd (%rbp), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1     # ymm1 = tmp_ij * C[j][l..l+3]
        vaddpd  (%r12), %ymm1, %ymm1    #       += D[l..l+3] (already beta-scaled)
        vmovupd %ymm1, (%r12)
        add     $32, %r12
        add     $32, %rbp
        sub     $4, %rdx
        jmp     .Lc4
.Lct:
        test    %rdx, %rdx
        jz      .Lcd
.Lc1:
        vmovsd  (%rbp), %xmm2
        vmulsd  %xmm2, %xmm0, %xmm2     # tmp_ij * C[j][l]
        vaddsd  (%r12), %xmm2, %xmm2
        vmovsd  %xmm2, (%r12)
        add     $8, %r12
        add     $8, %rbp
        dec     %rdx
        jnz     .Lc1
.Lcd:
        dec     %rax
        jnz     .Lp2_j
        lea     (%r15, %rsi, 8), %r15   # next tmp row
        lea     (%r10, %rcx, 8), %r10   # next D row
        dec     %rdi
        jnz     .Lp2_row

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
