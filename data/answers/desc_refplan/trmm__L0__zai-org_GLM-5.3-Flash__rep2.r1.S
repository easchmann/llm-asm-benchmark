# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes, in place (row-major, unit lower triangular A):
#   for i in 0..m-1:
#     for j in 0..n-1:
#       B[i*n+j] = alpha * (B[i*n+j] + sum_{k=i+1..m-1} A[k*m+i] * B[k*n+j])
#
# Row i only reads rows k > i, which are still untouched at that point,
# so the update can be done in place, processing rows in increasing i.
#
# AVX (256-bit) for the vector body; scalar tails for the rest.
# All loops are while-style so nothing is executed when a body is empty
# (e.g. n < 4 makes the vector column count n & -4 equal to 0).
        .text
        .globl  trmm
        .type   trmm, @function

# Register map (System V: m=rdi, n=rsi, alpha=xmm0, A=rdx, B=rcx):
#   rdi : m (constant)
#   rsi : n (constant)
#   rdx : A base (constant)
#   rbx : column index j                 (callee-saved)
#   r12 : n & -4  (vector body length)   (callee-saved)
#   r8  : &B[i][0]        (current target row)
#   r9  : i (row index)
#   r10 : &B[k][0]        (source row) / scratch
#   rax : &A[k][i]        (advances by 8*m per k)
#   r11 : k
#   ymm0: alpha broadcast (xmm0 low lane keeps alpha for scalar code)
#   ymm2: broadcast of A[k][i]
#   ymm3: vector accumulator / temp
trmm:
        push    %rbx
        push    %r12

        vbroadcastsd %xmm0, %ymm0        # ymm0 = alpha in all lanes

        mov     %rsi, %r12
        and     $-4, %r12                # r12 = n & ~3 (vector column count)

        mov     %rcx, %r8                # r8 = B (row i pointer, starts at row 0)
        xor     %r9d, %r9d               # i = 0

.Li_loop:                                # for i = 0 .. m-1
        mov     %r9, %r11
        inc     %r11                     # k = i + 1
        cmp     %rdi, %r11
        jae     .Lscale_row              # k >= m : nothing to accumulate

        # rax = &A[i+1][i] = A + 8*((i+1)*m + i)
        mov     %r11, %r10
        imul    %rdi, %r10
        lea     (%rdx,%r10,8), %rax
        lea     (%rax,%r9,8), %rax
        # r10 = &B[i+1][0]
        lea     (%r8,%rsi,8), %r10

.Lk_loop:                                # for k = i+1 .. m-1
        vmovsd  (%rax), %xmm1
        vbroadcastsd %xmm1, %ymm2        # ymm2 = A[k][i] broadcast

        xor     %ebx, %ebx               # j = 0
.Lv_loop:                                # vector body: while (j < r12)
        cmp     %r12, %rbx
        jae     .Ltail_check
        vmovupd (%r10,%rbx,8), %ymm3     # B[k][j..j+3]
        vmulpd  %ymm2, %ymm3, %ymm3      # A[k][i] * B[k][j..j+3]
        vaddpd  (%r8,%rbx,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)      # B[i][j..j+3] += ...
        add     $4, %rbx
        jmp     .Lv_loop

.Ltail_check:
        cmp     %rsi, %rbx
        jae     .Lk_next
.Ls_loop:                                # scalar tail: r12 <= j < n (while)
        vmovsd  (%r10,%rbx,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  (%r8,%rbx,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        inc     %rbx
        cmp     %rsi, %rbx
        jb      .Ls_loop

.Lk_next:
        lea     (%rax,%rdi,8), %rax      # &A[k][i] += 8*m
        lea     (%r10,%rsi,8), %r10      # &B[k][0] += 8*n
        inc     %r11                     # k++
        cmp     %rdi, %r11
        jb      .Lk_loop

.Lscale_row:                             # scale row i by alpha
        xor     %ebx, %ebx               # j = 0
.Lsv_loop:                               # vector body: while (j < r12)
        cmp     %r12, %rbx
        jae     .Lss_check
        vmovupd (%r8,%rbx,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        add     $4, %rbx
        jmp     .Lsv_loop

.Lss_check:
        cmp     %rsi, %rbx
        jae     .Lrow_done
.Lss_loop:                               # scalar tail: r12 <= j < n (while)
        vmovsd  (%r8,%rbx,8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        inc     %rbx
        cmp     %rsi, %rbx
        jb      .Lss_loop

.Lrow_done:
        lea     (%r8,%rsi,8), %r8        # &B[i][0] += 8*n
        inc     %r9                      # i++
        cmp     %rdi, %r9
        jb      .Li_loop

        vzeroupper
        pop     %r12
        pop     %rbx
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
