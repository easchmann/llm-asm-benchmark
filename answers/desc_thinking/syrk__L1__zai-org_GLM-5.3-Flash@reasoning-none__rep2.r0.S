# syrk.S
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C (n x n) and A (n x m) are row-major.  For every 0 <= j <= i < n:
#     C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
# Entries of C above the diagonal (j > i) are left unchanged.
#
# System V AMD64 args: n -> rdi, m -> rsi, alpha -> xmm0, beta -> xmm1,
#                      C -> rdx, A -> rcx
#
# Register usage:
#   r12 = n, r13 = m, r14 = C, r15 = A
#   rbp = &A[i][0], r9 = &A[j][0], rbx = &C[i][j]
#   r10 = i, r11 = j, rsi = 8*m (A row stride in bytes)
#   xmm0 = alpha (kept), xmm1 = beta (kept)
#   xmm2 = dot accumulator, xmm3..xmm6 / ymm3..ymm4 = temporaries

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $8, %rsp                  # keep rsp 16-byte aligned

        mov     %rdi, %r12                # r12 = n
        mov     %rsi, %r13                # r13 = m
        mov     %rdx, %r14                # r14 = C
        mov     %rcx, %r15                # r15 = A

        mov     %r13, %rsi
        shl     $3, %rsi                  # rsi = 8*m : A row stride in bytes

        xor     %r10, %r10                # i = 0
.Li_loop:
        cmp     %r12, %r10
        jge     .Ldone                    # i >= n ?

        mov     %r10, %rax
        imul    %rsi, %rax                # i * 8m
        lea     (%r15,%rax), %rbp         # rbp = &A[i][0]

        mov     %r10, %rax
        imul    %r12, %rax
        shl     $3, %rax                  # i * 8n
        lea     (%r14,%rax), %rbx         # rbx = &C[i][0]

        xor     %r11, %r11                # j = 0
        mov     %r15, %r9                 # r9 = &A[j][0]
.Lj_loop:
        # ---------- dot = sum_k A[i][k] * A[j][k] ---------------------------
        vxorpd  %xmm2, %xmm2, %xmm2       # accumulator (low lane)
        mov     %r9,  %rdx                # rdx = &A[j][k]
        mov     %rbp, %r8                 # r8  = &A[i][k]
        mov     %r13, %rcx
        shr     $2, %rcx                  # number of 4-element chunks
        jz      .Lrem_start
.Lvec:
        vmovupd (%rdx), %ymm3             # A[j][k..k+3]
        vmovupd (%r8),  %ymm4             # A[i][k..k+3]
        vmulpd  %ymm4, %ymm3, %ymm3       # p0..p3 = elementwise products
        vextractf128 $1, %ymm3, %xmm5     # xmm5 = (p2, p3)
        vshufpd $1, %xmm3, %xmm3, %xmm6   # xmm6 = (p1, p0)
        vaddsd  %xmm3, %xmm2, %xmm2       # acc += p0
        vaddsd  %xmm6, %xmm2, %xmm2       # acc += p1
        vaddsd  %xmm5, %xmm2, %xmm2       # acc += p2
        vshufpd $1, %xmm5, %xmm5, %xmm6   # xmm6 = (p3, p2)
        vaddsd  %xmm6, %xmm2, %xmm2       # acc += p3
        add     $32, %rdx
        add     $32, %r8
        dec     %rcx
        jnz     .Lvec
.Lrem_start:
        mov     %r13, %rcx
        and     $3, %rcx                  # m % 4 leftover elements
        jz      .Ldot_done
.Lrem:
        vmovsd  (%rdx), %xmm3
        vmulsd  (%r8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        add     $8, %rdx
        add     $8, %r8
        dec     %rcx
        jnz     .Lrem
.Ldot_done:
        # ---------- C[i][j] = beta * C[i][j] + alpha * dot ------------------
        vmulsd  %xmm0, %xmm2, %xmm3       # alpha * dot
        vmovsd  (%rbx), %xmm4             # C[i][j]
        vmulsd  %xmm1, %xmm4, %xmm4       # beta * C[i][j]
        vaddsd  %xmm3, %xmm4, %xmm4       # beta*C + alpha*dot
        vmovsd  %xmm4, (%rbx)

        add     $8, %rbx                  # next column of C
        add     %rsi, %r9                 # r9 = &A[j+1][0]
        inc     %r11
        cmp     %r10, %r11
        jle     .Lj_loop                  # while (j <= i)

        inc     %r10
        jmp     .Li_loop

.Ldone:
        add     $8, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   syrk, .-syrk
