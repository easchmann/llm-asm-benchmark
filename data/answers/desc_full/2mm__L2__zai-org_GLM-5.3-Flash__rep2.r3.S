# ---------------------------------------------------------------------------
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes D = alpha*A*B*C + beta*D  (row-major, double precision).
#   A is ni x nk, B is nk x nj, C is nj x nl, D is ni x nl (in/out),
#   tmp is ni x nj scratch holding alpha*A*B.
#
# Integer args:  ni=rdi, nj=rsi, nk=rdx, nl=rcx, tmp=r8, A=r9
# Stack args:    B=[rsp_entry+8], C=[rsp_entry+16], D=[rsp_entry+24]
#                After prologue (6 pushes + sub $48 => 96 bytes),
#                relative to working rsp:  B=104(%rsp), C=112(%rsp),
#                D=120(%rsp).
# FP args:       alpha=xmm0, beta=xmm1
#
# GNU assembler, AT&T syntax, x86-64 System V. AVX/AVX2 (no AVX-512).
# No function calls. Sizes are runtime arguments (>= 1).
# ---------------------------------------------------------------------------
        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 4

# Callee-saved:
#   rbx = row counter        rbp = nj        r15 = nl
#   r12 = B base             r13 = C base    r14 = D row pointer
#   r9  = A row pointer      r8  = tmp base (persist into phase 2)
# Scratch:
#   rdx = nk, rdi = k index, rsi = B/C row, rcx = j bytes,
#   rax = vector byte bound, r10 = tmp/D row, r11 = row bytes
#   ymm0 = alpha (x4), ymm15 = beta (x4), ymm1 = broadcast scalar,
#   ymm2/ymm3 = temps

mm2:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $48, %rsp

        # Stack frame layout (rsp-relative after prologue):
        #   104(%rsp) = B       (stack arg 1)
        #   112(%rsp) = C       (stack arg 2)
        #   120(%rsp) = D       (stack arg 3)
        #    32(%rsp) = alpha broadcast source
        #    40(%rsp) = beta  broadcast source

        mov     104(%rsp), %r12         # B
        mov     112(%rsp), %r13         # C
        mov     120(%rsp), %r14         # D

        mov     %rsi, %rbp              # nj
        mov     %rcx, %r15              # nl
        mov     %rdi, %rbx              # row counter
        mov     %rdi, (%rsp)            # save ni

        # Broadcast alpha -> ymm0, beta -> ymm15 (all four lanes).
        # Save scalars on the stack so we can broadcast from memory.
        vmovsd  %xmm0, 32(%rsp)
        vmovsd  %xmm1, 40(%rsp)
        vbroadcastsd 32(%rsp), %ymm0
        vbroadcastsd 40(%rsp), %ymm15

# ==================== Phase 1: tmp = alpha * (A*B) =====================
        mov     %r8, %r10               # r10 = tmp row pointer
.Lrow1:
        vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = 0

        mov     %rbp, %rax
        and     $-4, %rax
        shl     $3, %rax                # rax = (nj & ~3) * 8 bytes

        # ---- zero the tmp row ----
        xor     %rcx, %rcx
.Lz_v:
        cmp     %rax, %rcx
        jae     .Lz_t
        vmovups %ymm2, (%r10,%rcx)
        add     $32, %rcx
        jmp     .Lz_v
.Lz_t:
        mov     %rbp, %r11
        shl     $3, %r11                # r11 = nj * 8 (row bytes)
.Lz_s:
        cmp     %r11, %rcx
        jae     .Lz_done
        vmovsd  %xmm2, (%r10,%rcx)
        add     $8, %rcx
        jmp     .Lz_s
.Lz_done:

        # ---- accumulate over k: tmprow += A[i][k] * B[k][:] ----
        mov     %r12, %rsi              # rsi = B row 0
        xor     %rdi, %rdi              # k = 0
.Lk1:
        cmp     %rdx, %rdi              # k < nk ?
        jae     .Lkscale
        vbroadcastsd (%r9,%rdi,8), %ymm1    # ymm1 = A[i][k]
        xor     %rcx, %rcx
.La1_v:
        cmp     %rax, %rcx
        jae     .La1_t
        vmovups (%rsi,%rcx), %ymm2      # B[k][j..j+3]
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovups (%r10,%rcx), %ymm3      # tmp[i][j..j+3]
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovups %ymm3, (%r10,%rcx)
        add     $32, %rcx
        jmp     .La1_v
.La1_t:
        cmp     %r11, %rcx
        jae     .Lk1next
        vmovsd  (%rsi,%rcx), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%r10,%rcx), %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r10,%rcx)
        add     $8, %rcx
        jmp     .La1_t
.Lk1next:
        lea     (%rsi,%rbp,8), %rsi     # next B row (rsi += nj*8)
        inc     %rdi
        jmp     .Lk1

        # ---- tmprow *= alpha ----
.Lkscale:
        xor     %rcx, %rcx
.Lal_v:
        cmp     %rax, %rcx
        jae     .Lal_t
        vmovups (%r10,%rcx), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovups %ymm2, (%r10,%rcx)
        add     $32, %rcx
        jmp     .Lal_v
.Lal_t:
        cmp     %r11, %rcx
        jae     .Lrow1next
        vmovsd  (%r10,%rcx), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%rcx)
        add     $8, %rcx
        jmp     .Lal_t
.Lrow1next:
        lea     (%r9,%rdx,8), %r9       # next A row (r9 += nk*8)
        lea     (%r10,%rbp,8), %r10     # next tmp row (r10 += nj*8)
        dec     %rbx
        jnz     .Lrow1

# ==================== Phase 2: D = beta*D + tmp*C ======================
        mov     (%rsp), %rbx            # row counter = ni
.Lrow2:
        mov     %r14, %r10              # r10 = D row pointer

        mov     %r15, %rax
        and     $-4, %rax
        shl     $3, %rax                # rax = (nl & ~3) * 8 bytes

        # ---- Drow *= beta ----
        xor     %rcx, %rcx
.Lb_v:
        cmp     %rax, %rcx
        jae     .Lb_t
        vmovups (%r10,%rcx), %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovups %ymm2, (%r10,%rcx)
        add     $32, %rcx
        jmp     .Lb_v
.Lb_t:
        mov     %r15, %r11
        shl     $3, %r11                # r11 = nl * 8 (row bytes)
.Lb_s:
        cmp     %r11, %rcx
        jae     .Lk2top
        vmovsd  (%r10,%rcx), %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%rcx)
        add     $8, %rcx
        jmp     .Lb_s
.Lk2top:
        # ---- accumulate over k: Drow += tmp[i][k] * C[k][:] ----
        mov     %r13, %rsi              # rsi = C row 0
        xor     %rdi, %rdi              # k = 0
.Lk2:
        cmp     %rbp, %rdi              # k < nj ?
        jae     .Lrow2next
        vbroadcastsd (%r8,%rdi,8), %ymm1    # ymm1 = tmp[i][k]
        xor     %rcx, %rcx
.La2_v:
        cmp     %rax, %rcx
        jae     .La2_t
        vmovups (%rsi,%rcx), %ymm2      # C[k][j..j+3]
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovups (%r10,%rcx), %ymm3      # D[i][j..j+3]
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovups %ymm3, (%r10,%rcx)
        add     $32, %rcx
        jmp     .La2_v
.La2_t:
        cmp     %r11, %rcx
        jae     .Lk2next
        vmovsd  (%rsi,%rcx), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%r10,%rcx), %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r10,%rcx)
        add     $8, %rcx
        jmp     .La2_t
.Lk2next:
        lea     (%rsi,%r15,8), %rsi     # next C row (rsi += nl*8)
        inc     %rdi
        jmp     .Lk2
.Lrow2next:
        lea     (%r14,%r15,8), %r14     # next D row (r14 += nl*8)
        lea     (%r8,%rbp,8), %r8       # next tmp row (r8 += nj*8)
        dec     %rbx
        jnz     .Lrow2

        vzeroupper
        add     $48, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
