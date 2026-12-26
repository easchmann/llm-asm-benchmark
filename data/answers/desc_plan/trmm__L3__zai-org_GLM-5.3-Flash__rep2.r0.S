# trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B := alpha * A^T * B, where A is unit lower triangular (m x m)
# and B is m x n, both row-major.  A's diagonal is treated as 1 and only
# strictly-lower entries are read.  B is overwritten in place.
#
# Algorithm (in place, k ascending):
#   for k = 0 .. m-1:
#       alpha-scale row k of B            (this realizes the "1" diagonal)
#       for i = 0 .. k-1:
#           row B[i,:] += A[k,i] * row B[k,:]
# At step k, row k has not been touched yet by any earlier step (earlier
# steps only scatter into rows < k' < k), so it still holds original data.
#
# Columns are processed in blocks of 4 doubles with AVX (256-bit), the
# n mod 4 leftover columns are handled by a scalar tail.
# Only SSE2 / AVX / AVX2 are used; no AVX-512; no function calls.

        .text
        .globl  trmm
        .p2align 4

trmm:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
        mov     %rdi, %rbx              # rbx = m
        mov     %rdx, %r13              # r13 = A base
        mov     %rcx, %r14              # r14 = B base
        shl     $3, %rsi
        mov     %rsi, %rbp              # rbp = n8  = n*8  (B row stride, bytes)
        shl     $3, %rdi
        mov     %rdi, %r12              # r12 = m8  = m*8  (A row stride, bytes)

        vbroadcastsd %xmm0, %ymm15      # ymm15 = alpha in all 4 lanes
                                        # (xmm0 keeps the scalar alpha for the tail)

        mov     %rbp, %rax
        and     $-32, %rax              # rax = byte limit of the vector part
                                        #     = (n & ~3) * 8, always a multiple of 32

        xor     %r15d, %r15d            # r15 = column-block byte offset within a row

        # ------------------------------------------------------------------
        # Vector part: 4-column blocks, offset r15 = 0, 32, 64, ...
        # ------------------------------------------------------------------
.Lblocks:
        cmp     %rax, %r15
        jae     .Ltail

        lea     (%r14,%r15), %r8        # r8  = bp : &B[k][r15/8], starts at row 0
        mov     %r13, %r9               # r9  = ap : &A[k][0],     starts at row 0
        xor     %esi, %esi              # rsi = k = 0

.Lkloop:
        # diagonal step: alpha-scale the row-k chunk (unit diagonal of A)
        vmovupd (%r8), %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm1, (%r8)

        # i loop: scatter into rows 0..k-1, exactly k iterations
        mov     %r9,  %r10              # r10 = ai : &A[k][i], starts at &A[k][0]
        lea     (%r14,%r15), %r11       # r11 = bi : &B[i][block], starts at row 0
        mov     %rsi, %rcx              # rcx = k (i-loop trip count)
        test    %rcx, %rcx
        jz      .Linext
.Liloop:
        vbroadcastsd (%r10), %ymm3      # ymm3 = A(k,i) in all lanes
        vmovupd  (%r11), %ymm2          # ymm2 = B[i][block]
        vmulpd   %ymm1, %ymm3, %ymm4    # ymm4 = A(k,i) * alpha-scaled row k
        vaddpd   %ymm4, %ymm2, %ymm2
        vmovupd  %ymm2, (%r11)
        add     $8, %r10
        add     %rbp, %r11
        dec     %rcx
        jnz     .Liloop
.Linext:
        add     %rbp, %r8               # bp -> row k+1
        add     %r12, %r9               # ap -> A row k+1
        inc     %rsi
        cmp     %rbx, %rsi
        jb      .Lkloop

        add     $32, %r15
        jmp     .Lblocks

        # ------------------------------------------------------------------
        # Scalar tail: columns j = (n & ~3) .. n-1, one column at a time.
        # Here r15 == (n & ~3) * 8, i.e. the byte offset of the first tail
        # column inside a row.
        # ------------------------------------------------------------------
.Ltail:
        mov     %rbp, %rax
        and     $24, %eax               # remaining tail bytes (0, 8, 16 or 24)
        test    %rax, %rax
        jz      .Ldone

.Ltailcols:
        lea     (%r14,%r15), %r8        # r8  = &B[k][j], starts at row 0
        mov     %r13, %r9               # r9  = &A[k][0]
        xor     %esi, %esi              # rsi = k = 0

.Ltkloop:
        # diagonal step: alpha-scale B[k][j]
        movsd   (%r8), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, (%r8)

        mov     %r9,  %r10              # r10 = &A[k][i]
        lea     (%r14,%r15), %r11       # r11 = &B[i][j]
        mov     %rsi, %rcx
        test    %rcx, %rcx
        jz      .Ltinext
.Ltiloop:
        movsd   (%r10), %xmm3           # A(k,i)
        mulsd   %xmm1, %xmm3            # A(k,i) * alpha-scaled B[k][j]
        addsd   (%r11), %xmm3           # + B[i][j]
        movsd   %xmm3, (%r11)
        add     $8, %r10
        add     %rbp, %r11
        dec     %rcx
        jnz     .Ltiloop
.Ltinext:
        add     %rbp, %r8
        add     %r12, %r9
        inc     %rsi
        cmp     %rbx, %rsi
        jb      .Ltkloop

        add     $8, %r15                # next tail column
        sub     $8, %rax
        jnz     .Ltailcols

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   trmm, .-trmm
        .type   trmm, @function
