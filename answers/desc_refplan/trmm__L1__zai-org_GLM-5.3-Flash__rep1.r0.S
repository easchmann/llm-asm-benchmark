# void trmm(long m, long n, double alpha, const double *A, double *B)
# System V: m=%rdi, n=%rsi, alpha=%xmm0, A=%rdx, B=%rcx
# B[i][j] <- alpha * (B[i][j] + sum_{k>i} A[k][i] * B[k][j])
        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        push    %rbx
        push    %r12

        vbroadcastsd %xmm0, %ymm0        # ymm0 = alpha broadcast (low lane = alpha)

        mov     %rsi, %r12               # r12 = n4 = n & -4 (vector part length)
        and     $-4, %r12

        xor     %r9d, %r9d               # i = 0
        mov     %rcx, %r8                # r8 = B (row i pointer)

.Lrow_loop:
        cmp     %rdi, %r9                # i < m ?
        jge     .Ldone
        lea     1(%r9), %r11             # k = i+1
        cmp     %rdi, %r11
        jge     .Lscale_row              # i == m-1: only scale
        # A pointer: &A[k][i] = A + 8*(k*m + i), k = i+1
        mov     %r11, %rax
        imul    %rdi, %rax
        add     %r9, %rax
        lea     (%rdx,%rax,8), %rax
        # B row k pointer: r10 = r8 + 8*n  (row i+1)
        lea     (%r8,%rsi,8), %r10

.Lk_loop:
        xor     %ebx, %ebx               # j = 0
        vbroadcastsd (%rax), %ymm2        # ymm2 = A[k][i]

.Lvec:
        cmp     %r12, %rbx               # j < n4 ?
        jge     .Lscal
        vmovupd (%r8,%rbx,8), %ymm3       # B[i][j..j+3]
        vmulpd  %ymm2, %ymm3, %ymm3       # *= A[k][i]
        vaddpd  (%r10,%rbx,8), %ymm3, %ymm3   # += B[k][j..j+3]
        vmovupd %ymm3, (%r8,%rbx,8)
        add     $4, %rbx
        jmp     .Lvec

.Lscal:
        cmp     %rsi, %rbx               # j < n ?
        jge     .Lknext
        vmovsd  (%r8,%rbx,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  (%r10,%rbx,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        inc     %rbx
        jmp     .Lscal

.Lknext:
        lea     (%rax,%rdi,8), %rax      # &A[k][i] += 8*m
        lea     (%r10,%rsi,8), %r10      # B row k += 8*n
        inc     %r11
        cmp     %rdi, %r11               # k < m ?
        jl      .Lk_loop

.Lscale_row:
        xor     %ebx, %ebx               # j = 0
.Lsvec:
        cmp     %r12, %rbx
        jge     .Lsscal
        vmulpd  (%r8,%rbx,8), %ymm0, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        add     $4, %rbx
        jmp     .Lsvec

.Lsscal:
        cmp     %rsi, %rbx
        jge     .Lrownx
        vmulsd  (%r8,%rbx,8), %xmm0, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        inc     %rbx
        jmp     .Lsscal

.Lrownx:
        lea     (%r8,%rsi,8), %r8        # next row of B
        inc     %r9
        jmp     .Lrow_loop

.Ldone:
        pop     %r12
        pop     %rbx
        vzeroupper
        ret
        .size   trmm, .-trmm
