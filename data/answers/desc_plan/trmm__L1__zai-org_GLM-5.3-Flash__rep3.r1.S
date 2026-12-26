# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# System V AMD64: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# for each row i of B, in increasing order:
#     for each column j of B:
#         B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
#
# A is m x m unit lower triangular (only entries below the diagonal are read),
# B is m x n, both row-major, 8-byte strides.

        .text
        .align  16
        .globl  trmm
        .type   trmm, @function
trmm:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $8, %rsp

# ---- register setup -------------------------------------------------------
        mov     %rsi, %rbx          # rbx = n (column count)
        mov     %rcx, %r15          # r15 = B base pointer
        mov     %rdx, %rcx          # rcx = A base pointer
        mov     %rdi, %r12          # r12 = m

        mov     %rsi, %r14
        shl     $3, %r14            # r14 = 8*n  (B row stride in bytes)
        mov     %r12, %r13
        shl     $3, %r13            # r13 = 8*m  (A row stride in bytes)
        mov     %rsi, %r11
        and     $-4, %r11           # r11 = nv = n & ~3 (vector-loop column limit)

        movsd   %xmm0, (%rsp)
        vbroadcastsd (%rsp), %ymm2 # ymm2 = alpha broadcast to 4 lanes
                                   # (xmm0 kept untouched for the scalar tail)

        xor     %edi, %edi          # i = 0

# ---- outer loop over rows i of B ------------------------------------------
.Lrow:
        mov     %rdi, %rax
        imul    %r14, %rax          # rax = i * 8n
        lea     (%r15, %rax), %rdx  # rdx = write pointer &B[i][0]
        xor     %esi, %esi          # j = 0

# ---- vector loop: 4 columns at a time, j = 0 .. nv-1 ----------------------
.Lchunk:
        cmp     %r11, %rsi
        jae     .Lrem
        lea     (%rcx, %rdi, 8), %r8    # r8 = &A[0][i]  (A + 8*i)
        add     %r13, %r8               # r8 = &A[i+1][i] (first k = i+1)
        lea     (%rdx, %r14), %r9       # r9 = &B[i+1][j]
        vpxor   %ymm0, %ymm0, %ymm0     # zero the 4-lane accumulator
        mov     %r12, %r10
        sub     %rdi, %r10
        dec     %r10                    # r10 = m - 1 - i iterations
        jle     .Lkdone_v               # skip k loop if empty (e.g. m == 1)
.Lkloop_v:
        vbroadcastsd (%r8), %ymm1     # ymm1 = A[k][i] in all lanes
        vmovupd (%r9), %ymm3          # ymm3 = B[k][j..j+3]
        vmulpd  %ymm1, %ymm3, %ymm4   # A[k][i] * B[k][j..j+3]
        vaddpd  %ymm4, %ymm0, %ymm0
        add     %r13, %r8             # next A row (same column i)
        add     %r14, %r9             # next B row (same 4-column chunk)
        dec     %r10
        jne     .Lkloop_v
.Lkdone_v:
        vmovupd (%rdx), %ymm3         # B[i][j..j+3]
        vaddpd  %ymm0, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3   # * alpha
        vmovupd %ymm3, (%rdx)
        add     $32, %rdx
        add     $4, %rsi
        jmp     .Lchunk

# ---- scalar remainder: columns nv .. n-1 (at most 3) ----------------------
.Lrem:
        cmp     %rbx, %rsi
        jae     .Lrowdone
        lea     (%rcx, %rdi, 8), %r8    # r8 = &A[0][i]
        add     %r13, %r8               # r8 = &A[i+1][i] (first k = i+1)
        lea     (%rdx, %r14), %r9       # r9 = &B[i+1][j]
        vxorpd  %xmm5, %xmm5, %xmm5
        mov     %r12, %r10
        sub     %rdi, %r10
        dec     %r10
        jle     .Lkdone_s
.Lkloop_s:
        movsd   (%r8), %xmm6          # A[k][i]
        mulsd   (%r9), %xmm6          # * B[k][j]
        addsd   %xmm6, %xmm5
        add     %r13, %r8
        add     %r14, %r9
        dec     %r10
        jne     .Lkloop_s
.Lkdone_s:
        movsd   (%rdx), %xmm6         # B[i][j]
        addsd   %xmm5, %xmm6
        mulsd   %xmm0, %xmm6          # * alpha
        movsd   %xmm6, (%rdx)
        add     $8, %rdx
        inc     %rsi
        cmp     %rbx, %rsi
        jb      .Lrem

.Lrowdone:
        inc     %rdi
        cmp     %r12, %rdi
        jb      .Lrow

        vzeroupper
        add     $8, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   trmm, .-trmm
