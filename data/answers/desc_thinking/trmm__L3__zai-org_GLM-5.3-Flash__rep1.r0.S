# ---------------------------------------------------------------------------
# trmm.S
#
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes   B := alpha * A^T * B   where A (m x m) is UNIT LOWER TRIANGULAR
# (diagonal taken as 1, only entries with row k > column i are read) and
# B (m x n) is overwritten in place.  Both matrices are row-major.
#
# Proof of update rule (per element):
#   A^T B (i,j) = sum_k A(k,i) B(k,j)
#   A(k,i) is 1 for k==i, garbage for k<i (skipped), so
#   B_out(i,j) = alpha * ( B_in(i,j) + sum_{k>i} A(k,i) * B_in(k,j) )
#
# Rows are processed in INCREASING i: while updating row i we only read rows
# k > i, which have not been modified yet, so in-place is safe.
#
# Vectorization: for each row i, blocks of 16 columns use 4 accumulators
# (breaks the FMA dependency chain), blocks of 4 columns use 1 accumulator,
# and up to 3 trailing columns are handled scalar.  All vector code is VEX
# encoded (AVX/AVX2/FMA), no AVX-512.
#
# Registers used (System V args: m=rdi, n=rsi, alpha=xmm0, A=rdx, B=rcx):
#   r8 = m          r9 = (n & ~3)*8     r10 = A        r11 = B
#   r12 = current B row                 r13 = n*8      rbx = m*8
#   r14 = &A(i+1, i) (column pointer)   r15 = one-past end of that column
#   rbp = m*m*8     rdi = i             rsi = column byte offset
#   rdx = (n & ~15)*8 ; rax/rcx scratch ; ymm0-4 acc/bcast ; ymm15 alpha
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
        sub     $24, %rsp               # keeps %rsp 16-byte aligned

        # ---- stash arguments ----
        mov     %rdi, %r8               # m
        mov     %rsi, %r9               # n (temporary)
        mov     %rdx, %r10              # A
        mov     %rcx, %r11              # B

        # ---- save & broadcast alpha ----
        vmovsd  %xmm0, (%rsp)           # alpha on stack (for scalar tail)
        vbroadcastsd %xmm0, %ymm15     # alpha in all lanes

        # ---- strides ----
        mov     %r8, %rbx
        shl     $3, %rbx                # rbx = m*8      (A row stride)
        mov     %r8, %rax
        imul    %rbx, %rax
        mov     %rax, %rbp              # rbp = m*m*8    (size of A)
        mov     %r9, %r13
        shl     $3, %r13                # r13 = n*8      (B row stride)

        # ---- column-loop limits ----
        mov     %r9, %rdx
        and     $-16, %rdx
        shl     $3, %rdx                # rdx = (n & ~15)*8 : end of 16-wide blocks
        mov     %r9, %rax
        and     $-4, %rax
        shl     $3, %rax
        mov     %rax, %r9               # r9  = (n & ~3)*8  : end of 4-wide blocks

        mov     %r11, %r12              # r12 = current B row pointer
        xor     %edi, %edi              # i = 0

.Lrow_loop:
        # ---- r14 = &A(i+1, i) = A + (i+1)*m*8 + i*8 ----
        lea     (%r10,%rdi,8), %rax     # A + 8*i
        mov     %rdi, %rcx
        imul    %rbx, %rcx              # i*m*8
        add     %rcx, %rax
        add     %rbx, %rax              # start of column i below diagonal
        mov     %rax, %r14

        # ---- r15 = one past last element of column i ----
        #      = A + (m-1)*m*8 + i*8 + m*8 = A + m*m*8 + i*8
        lea     (%r10,%rdi,8), %rax
        add     %rbp, %rax
        mov     %rax, %r15

        xor     %esi, %esi              # column byte offset = 0

        # ================= 16-column blocks =================
.Lblk16:
        cmp     %rdx, %rsi
        jae     .Lblk4

        vmovupd (%r12,%rsi), %ymm0      # acc0 = B(i, c+0 .. c+3)
        vmovupd 32(%r12,%rsi), %ymm1    # acc1 = B(i, c+4 .. c+7)
        vmovupd 64(%r12,%rsi), %ymm2    # acc2 = B(i, c+8 .. c+11)
        vmovupd 96(%r12,%rsi), %ymm3    # acc3 = B(i, c+12 .. c+15)
        mov     %r14, %rax              # k-pointer over column i of A
        lea     (%r12,%rsi), %rcx
        add     %r13, %rcx              # &B(i+1, c)
.Lk16:
        vmovsd  (%rax), %xmm4
        vbroadcastsd %xmm4, %ymm4       # ymm4 = A(k, i)
        vfmadd231pd 0(%rcx), %ymm4, %ymm0
        vfmadd231pd 32(%rcx), %ymm4, %ymm1
        vfmadd231pd 64(%rcx), %ymm4, %ymm2
        vfmadd231pd 96(%rcx), %ymm4, %ymm3
        add     %rbx, %rax
        add     %r13, %rcx
        cmp     %r15, %rax
        jb      .Lk16

        vmulpd  %ymm15, %ymm0, %ymm0    # *= alpha
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm0, (%r12,%rsi)
        vmovupd %ymm1, 32(%r12,%rsi)
        vmovupd %ymm2, 64(%r12,%rsi)
        vmovupd %ymm3, 96(%r12,%rsi)
        add     $128, %rsi
        jmp     .Lblk16

        # ================= 4-column blocks =================
.Lblk4:
        cmp     %r9, %rsi
        jae     .Ltail

        vmovupd (%r12,%rsi), %ymm0
        mov     %r14, %rax
        lea     (%r12,%rsi), %rcx
        add     %r13, %rcx              # &B(i+1, c)
.Lk4:
        vmovsd  (%rax), %xmm4
        vbroadcastsd %xmm4, %ymm4
        vfmadd231pd (%rcx), %ymm4, %ymm0
        add     %rbx, %rax
        add     %r13, %rcx
        cmp     %r15, %rax
        jb      .Lk4

        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rsi)
        add     $32, %rsi
        jmp     .Lblk4

        # ================= scalar remainder (<= 3 columns) =================
.Ltail:
.Ltail_loop:
        cmp     %r13, %rsi
        jae     .Lrow_done
        vmovsd  (%r12,%rsi), %xmm0      # acc = B(i, j)
        mov     %r14, %rax
        lea     (%r12,%rsi), %rcx
        add     %r13, %rcx              # &B(i+1, j)
.Ltail_k:
        vmovsd  (%rax), %xmm1
        vmulsd  (%rcx), %xmm1, %xmm1    # A(k,i) * B(k,j)
        vaddsd  %xmm1, %xmm0, %xmm0
        add     %rbx, %rax
        add     %r13, %rcx
        cmp     %r15, %rax
        jb      .Ltail_k

        vmulsd  (%rsp), %xmm0, %xmm0    # *= alpha
        vmovsd  %xmm0, (%r12,%rsi)
        add     $8, %rsi
        jmp     .Ltail_loop

.Lrow_done:
        add     %r13, %r12              # advance to next B row
        inc     %rdi                    # ++i
        cmp     %r8, %rdi
        jb      .Lrow_loop

        vzeroupper
        add     $24, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   trmm, .-trmm
