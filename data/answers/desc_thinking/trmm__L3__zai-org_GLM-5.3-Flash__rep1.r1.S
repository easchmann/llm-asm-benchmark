# ---------------------------------------------------------------------------
# trmm.S
#
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes   B := alpha * A^T * B,  where A (m x m) is UNIT LOWER TRIANGULAR
# (diagonal taken as 1, only entries A(k,i) with k > i are read) and B
# (m x n, row-major) is overwritten in place.
#
# Per element:
#   B_out(i,j) = alpha * ( B_in(i,j) + sum_{k>i} A(k,i) * B_in(k,j) )
#
# In-place safety: rows are processed in INCREASING i; when row i is updated
# only rows k > i are read, and those have not been modified yet.
#
# Vectorization: columns are handled in blocks of 4 doubles (one ymm) for
# j < (n & ~3), the remaining 1..3 columns scalar.  Every accumulation
# (vector and scalar) uses FMA in the natural k order, so the numerics match
# a straightforward reference implementation.  Only AVX/FMA (VEX-encoded),
# no AVX-512.
#
# Register map (System V: m=%rdi n=%rsi alpha=%xmm0 A=%rdx B=%rcx):
#   r8  = m              r9  = n*8  (B row stride)
#   r10 = A              r11 = B
#   r12 = &B(i,0)        r13 = m*8  (A row stride)
#   r14 = &A(i+1, i)     r15 = &A(m, i)  (one-past end of column i)
#   rdi = i (row index)  rsi = column byte offset
#   rbx = (n & ~3)*8     rbp = m*m*8
#   rax/rcx scratch; ymm0/ymm1 accumulators/broadcast; ymm15 = alpha
# ---------------------------------------------------------------------------

        .section .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # ---- stash arguments ----
        mov     %rdi, %r8               # r8  = m
        mov     %rdx, %r10              # r10 = A
        mov     %rcx, %r11              # r11 = B

        # ---- alpha: all lanes of ymm15 (low lane used by scalar path too) ----
        vbroadcastsd %xmm0, %ymm15

        # ---- strides ----
        mov     %rsi, %r9
        shl     $3, %r9                 # r9  = n*8    (B row stride)
        mov     %r8, %r13
        shl     $3, %r13                # r13 = m*8    (A row stride)

        mov     %r8, %rax
        imul    %r13, %rax
        mov     %rax, %rbp              # rbp = m*m*8  (byte size of A)

        mov     %r9, %rbx
        and     $-32, %rbx              # rbx = (n & ~3)*8 : end of 4-column blocks

        xor     %edi, %edi              # i = 0

.Lrow:  # ==================== process row i of B ====================
        # r12 = &B(i, 0) = B + i*(n*8)
        mov     %rdi, %rax
        imul    %r9, %rax
        add     %r11, %rax
        mov     %rax, %r12

        # r14 = &A(i+1, i) = A + ((i+1)*m + i)*8
        mov     %rdi, %rax
        inc     %rax
        imul    %r8, %rax               # (i+1)*m
        add     %rdi, %rax              # + i
        shl     $3, %rax
        add     %r10, %rax
        mov     %rax, %r14

        # r15 = one past the bottom of column i = &A(m, i) = A + m*m*8 + i*8
        lea     (%r10,%rdi,8), %rax
        add     %rbp, %rax
        mov     %rax, %r15

        xor     %esi, %esi              # rsi = byte offset of column block

        # ---------------- 4-column vector blocks ----------------
.Lcol4:
        cmp     %rbx, %rsi
        jae     .Ltail

        vmovupd (%r12,%rsi), %ymm0      # ymm0 = B(i, j .. j+3)
        mov     %r14, %rax              # rax -> A(k, i), k = i+1
        mov     %r12, %rcx
        add     %rsi, %rcx
        add     %r9, %rcx               # rcx -> B(i+1, j)
.Lk4:
        vmovsd  (%rax), %xmm1           # A(k, i)
        vbroadcastsd %xmm1, %ymm1
        vfmadd231pd (%rcx), %ymm1, %ymm0    # ymm0 += A(k,i)*B(k, j..j+3)
        add     %r13, %rax
        add     %r9, %rcx
        cmp     %r15, %rax
        jb      .Lk4

        vmulpd  %ymm15, %ymm0, %ymm0    # *= alpha
        vmovupd %ymm0, (%r12,%rsi)
        add     $32, %rsi
        jmp     .Lcol4

        # ---------------- scalar remainder (1..3 columns) ----------------
.Ltail:
        cmp     %r9, %rsi
        jae     .Lnext
        vmovsd  (%r12,%rsi), %xmm0      # acc = B(i, j)
        mov     %r14, %rax
        mov     %r12, %rcx
        add     %rsi, %rcx
        add     %r9, %rcx               # rcx -> B(i+1, j)
.Lks:
        vmovsd  (%rax), %xmm1           # A(k, i)
        vfmadd231sd (%rcx), %xmm1, %xmm0    # acc += A(k,i)*B(k, j)
        add     %r13, %rax
        add     %r9, %rcx
        cmp     %r15, %rax
        jb      .Lks

        vmulsd  %xmm15, %xmm0, %xmm0    # *= alpha
        vmovsd  %xmm0, (%r12,%rsi)
        add     $8, %rsi
        jmp     .Ltail

.Lnext:
        inc     %rdi                    # ++i
        cmp     %r8, %rdi
        jb      .Lrow

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   trmm, .-trmm
