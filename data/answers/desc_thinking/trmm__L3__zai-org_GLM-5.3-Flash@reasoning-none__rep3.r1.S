# trmm.S -- GNU assembler (AT&T syntax), x86-64 Linux, System V ABI.
#
#   void trmm(long m, long n, double alpha, const double *A, double *B)
#
#   B := alpha * A^T * B      (in place)
#
# A is m x m unit lower triangular (row-major), B is m x n (row-major).
# Since (A^T)[i][k] = A[k][i] and A is lower triangular with unit diagonal:
#
#   B_out[i][j] = alpha * ( B_in[i][j] + sum_{k>i} A[k][i] * B_in[k][j] )
#
# Columns of B are mutually independent, so B is processed in column
# blocks (16 / 8 / 4 columns, then a "window" trick for the trailing
# n mod 4 columns).  Within one block rows are processed with ascending
# i: while row i is computed, every row >= i of that block still holds
# its original input values, which makes the in-place update safe.
# Row i of a block is accumulated in vector registers, scaled by alpha
# and stored.  Only uses AVX/AVX2 (no FMA, no AVX-512), makes no calls.

        .text
        .globl trmm
        .type  trmm, @function
        .p2align 4

trmm:
        push %rbx
        push %rbp
        push %r12
        push %r13
        push %r14
        push %r15

        mov  %rdx, %r14                 # r14 = A
        mov  %rcx, %r15                 # r15 = B
        mov  %rdi, %rbp
        shl  $3, %rbp                   # rbp = m*8 : A row stride (bytes)
        mov  %rsi, %r13
        shl  $3, %r13                   # r13 = n*8 : B row stride (bytes)
        vbroadcastsd %xmm0, %ymm15      # ymm15 = alpha in every lane
        xor  %rbx, %rbx                 # rbx = byte offset of current block

# ==================== 16-column blocks ====================
        mov  %rsi, %r8
        shr  $4, %r8                    # number of full 16-column blocks
        test %r8, %r8
        jz   .Lrem8
.Lb16:
        xor  %edx, %edx                 # i = 0
        mov  %r14, %r12                 # r12 = &A[i][i]
        lea  (%r15,%rbx), %r9           # r9 = &B[i][jb]
.Lrow16:
        vmovupd (%r9), %ymm0
        vmovupd 32(%r9), %ymm1
        vmovupd 64(%r9), %ymm2
        vmovupd 96(%r9), %ymm3
        lea  (%r12,%rbp), %r10          # r10 = &A[i+1][i]
        lea  (%r9,%r13), %r11           # r11 = &B[i+1][jb]
        mov  %rdi, %rcx
        sub  %rdx, %rcx
        dec  %rcx                       # rcx = m-i-1  (number of k's)
        jz   .Lf16
        .p2align 4
.Lk16:
        vbroadcastsd (%r10), %ymm4      # a = A[k][i]
        vmulpd (%r11), %ymm4, %ymm5     # a * B[k][jb..jb+3]
        vaddpd %ymm5, %ymm0, %ymm0
        vmulpd 32(%r11), %ymm4, %ymm5
        vaddpd %ymm5, %ymm1, %ymm1
        vmulpd 64(%r11), %ymm4, %ymm5
        vaddpd %ymm5, %ymm2, %ymm2
        vmulpd 96(%r11), %ymm4, %ymm5
        vaddpd %ymm5, %ymm3, %ymm3
        add  %rbp, %r10                 # next row of A (same column i)
        add  %r13, %r11                 # next row of B
        dec  %rcx
        jne  .Lk16
.Lf16:
        vmulpd %ymm15, %ymm0, %ymm0     # scale by alpha
        vmulpd %ymm15, %ymm1, %ymm1
        vmulpd %ymm15, %ymm2, %ymm2
        vmulpd %ymm15, %ymm3, %ymm3
        vmovupd %ymm0, (%r9)
        vmovupd %ymm1, 32(%r9)
        vmovupd %ymm2, 64(%r9)
        vmovupd %ymm3, 96(%r9)
        add  %r13, %r9                  # next output row i
        add  $1, %rdx                   # i++
        lea  8(%r12,%rbp), %r12         # &A[i][i] -> &A[i+1][i+1]
        cmp  %rdi, %rdx
        jb   .Lrow16
        add  $128, %rbx
        dec  %r8
        jne  .Lb16

# ==================== single 8-column block ====================
.Lrem8:
        mov  %rsi, %r8
        and  $15, %r8
        cmp  $8, %r8
        jb   .Lrem4
        xor  %edx, %edx
        mov  %r14, %r12
        lea  (%r15,%rbx), %r9
.Lrow8:
        vmovupd (%r9), %ymm0
        vmovupd 32(%r9), %ymm1
        lea  (%r12,%rbp), %r10
        lea  (%r9,%r13), %r11
        mov  %rdi, %rcx
        sub  %rdx, %rcx
        dec  %rcx
        jz   .Lf8
        .p2align 4
.Lk8:
        vbroadcastsd (%r10), %ymm4
        vmulpd (%r11), %ymm4, %ymm5
        vaddpd %ymm5, %ymm0, %ymm0
        vmulpd 32(%r11), %ymm4, %ymm5
        vaddpd %ymm5, %ymm1, %ymm1
        add  %rbp, %r10
        add  %r13, %r11
        dec  %rcx
        jne  .Lk8
.Lf8:
        vmulpd %ymm15, %ymm0, %ymm0
        vmulpd %ymm15, %ymm1, %ymm1
        vmovupd %ymm0, (%r9)
        vmovupd %ymm1, 32(%r9)
        add  %r13, %r9
        add  $1, %rdx
        lea  8(%r12,%rbp), %r12
        cmp  %rdi, %rdx
        jb   .Lrow8
        add  $64, %rbx
        sub  $8, %r8

# ==================== single 4-column block ====================
.Lrem4:
        cmp  $4, %r8
        jb   .Ltailchk
        xor  %edx, %edx
        mov  %r14, %r12
        lea  (%r15,%rbx), %r9
.Lrow4:
        vmovupd (%r9), %ymm0
        lea  (%r12,%rbp), %r10
        lea  (%r9,%r13), %r11
        mov  %rdi, %rcx
        sub  %rdx, %rcx
        dec  %rcx
        jz   .Lf4
        .p2align 4
.Lk4:
        vbroadcastsd (%r10), %ymm4
        vmulpd (%r11), %ymm4, %ymm5
        vaddpd %ymm5, %ymm0, %ymm0
        add  %rbp, %r10
        add  %r13, %r11
        dec  %rcx
        jne  .Lk4
.Lf4:
        vmulpd %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r9)
        add  %r13, %r9
        add  $1, %rdx
        lea  8(%r12,%rbp), %r12
        cmp  %rdi, %rdx
        jb   .Lrow4
        add  $32, %rbx
        sub  $4, %r8

# ==================== trailing n mod 4 columns ====================
.Ltailchk:
        test %r8, %r8                   # r = n & 3
        jz   .Ldone
        mov  %rsi, %rax
        and  $-4, %rax                  # n - (n mod 4)
        test %rax, %rax
        jz   .LtailS                    # n < 4 : fully scalar path

        # n >= 4: use one vector as a "window" over columns [n-4, n-1].
        # Every 32-byte window read ends exactly at the row end of B, so it
        # is always in bounds, even for k = m-1.  Only the last r lanes
        # (the true trailing columns, still untouched) are stored; the
        # remaining lanes compute garbage over already-updated columns and
        # are discarded.  Stores go through the per-row window pointer r9
        # (= &B[i][n-4]), so lane L lands in column n-4+L of row i.
        mov  %r8, %rax
        shl  $3, %rax                   # 8*r
        lea  (%rax,%rbx), %rax          # (n-r)*8 + 8*r = n*8
        sub  $32, %rax                  # byte offset of column n-4
        lea  (%r15,%rax), %r9           # r9 = &B[0][n-4]
        xor  %edx, %edx                 # i = 0
        mov  %r14, %r12
.LrowW:
        vmovupd (%r9), %ymm0
        lea  (%r12,%rbp), %r10          # r10 = &A[i+1][i]
        lea  (%r9,%r13), %r11           # row i+1 window
        mov  %rdi, %rcx
        sub  %rdx, %rcx
        dec  %rcx
        jz   .LfW
        .p2align 4
.LkW:
        vbroadcastsd (%r10), %ymm4
        vmulpd (%r11), %ymm4, %ymm5
        vaddpd %ymm5, %ymm0, %ymm0
        add  %rbp, %r10
        add  %r13, %r11
        dec  %rcx
        jne  .LkW
.LfW:
        vmulpd %ymm15, %ymm0, %ymm0     # scale by alpha
        cmp  $3, %r8
        jne  .Lwchk2
        vpermpd $1, %ymm0, %ymm1        # lane 1 (column n-3) -> low lane
        vmovsd %xmm1, 8(%r9)
.Lwchk2:
        cmp  $2, %r8
        jb   .Lwlast
        vpermpd $2, %ymm0, %ymm1        # lane 2 (column n-2) -> low lane
        vmovsd %xmm1, 16(%r9)
.Lwlast:
        vpermpd $3, %ymm0, %ymm1        # lane 3 (column n-1) -> low lane
        vmovsd %xmm1, 24(%r9)
        add  %r13, %r9                  # advance to row i+1 window
        add  $1, %rdx
        lea  8(%r12,%rbp), %r12
        cmp  %rdi, %rdx
        jb   .LrowW
        jmp  .Ldone

# n < 4 : plain scalar column passes (r8 = n, rbx = 0 here)
.LtailS:
        xor  %edx, %edx                 # i = 0
        mov  %r14, %r12                 # r12 = &A[i][i]
        lea  (%r15,%rbx), %r9           # r9 = &B[0][j]
.LrowS:
        vmovsd (%r9), %xmm0             # acc = B[i][j]
        lea  (%r12,%rbp), %r10
        lea  (%r9,%r13), %r11
        mov  %rdi, %rcx
        sub  %rdx, %rcx
        dec  %rcx
        jz   .LfS
        .p2align 4
.LkS:
        vmovsd (%r11), %xmm1            # B[k][j]
        vmulsd (%r10), %xmm1, %xmm1     # * A[k][i]
        vaddsd %xmm1, %xmm0, %xmm0
        add  %rbp, %r10
        add  %r13, %r11
        dec  %rcx
        jne  .LkS
.LfS:
        vmulsd %xmm15, %xmm0, %xmm0     # * alpha
        vmovsd %xmm0, (%r9)
        add  %r13, %r9
        add  $1, %rdx
        lea  8(%r12,%rbp), %r12
        cmp  %rdi, %rdx
        jb   .LrowS
        add  $8, %rbx
        dec  %r8
        jne  .LtailS

.Ldone:
        vzeroupper
        pop  %r15
        pop  %r14
        pop  %r13
        pop  %r12
        pop  %rbp
        pop  %rbx
        ret

        .size trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
