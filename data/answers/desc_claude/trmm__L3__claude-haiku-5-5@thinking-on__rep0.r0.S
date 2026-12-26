/* trmm: B := alpha * (L^T) * B, where L is m x m unit lower triangular (row-major)
 * and B is m x n (row-major), computed in place.
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * For each row i (ascending), with rows k > i of B still unmodified:
 *   B[i][j] = alpha * (B[i][j] + sum_{k>i} A[k][i] * B[k][j])
 * Uses AVX (4 doubles per step) with a scalar tail. No FMA, no AVX-512.
 */

    .text
    .globl trmm
    .type trmm, @function
trmm:
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    push    %rbx
    push    %r12
    push    %r13
    push    %r15

    mov     %rdi, %r15              # r15 = m
    mov     %rsi, %r8
    shl     $3, %r8                 # r8 = n*8  (B row stride in bytes)
    mov     %rdi, %r9
    shl     $3, %r9                 # r9 = m*8  (A row stride in bytes)
    lea     -32(%r8), %rsi          # rsi = limit for 4-wide loops (signed)
    vbroadcastsd %xmm0, %ymm15      # ymm15 = alpha (broadcast)
    xor     %r10d, %r10d            # r10 = i = 0
    mov     %rcx, %rbx              # rbx = &B[i][0]

.Lrow:
    # r11 = &A[i+1][i]
    mov     %r10, %rax
    inc     %rax
    imul    %r9, %rax               # (i+1)*m*8
    lea     (%rdx,%rax), %r11
    mov     %r10, %rax
    shl     $3, %rax                # i*8
    add     %rax, %r11
    # r12 = &B[i+1][0]
    lea     (%rbx,%r8), %r12
    # r13 = number of k values = m-1-i
    mov     %r15, %r13
    sub     %r10, %r13
    dec     %r13
    jle     .Lscale

.Lk:
    vbroadcastsd (%r11), %ymm14     # a = A[k][i]
    xor     %eax, %eax              # j byte offset = 0
.Lvec:
    cmp     %rsi, %rax
    jg      .Ltail
    vmovupd (%r12,%rax), %ymm1      # B[k][j..j+3]
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  (%rbx,%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%rax)      # B[i][j..j+3] += a * B[k][j..j+3]
    add     $32, %rax
    jmp     .Lvec
.Ltail:
    cmp     %r8, %rax
    jge     .Lknext
    vmovsd  (%r12,%rax), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  (%rbx,%rax), %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%rax)
    add     $8, %rax
    jmp     .Ltail
.Lknext:
    add     %r9, %r11               # next A[k][i] (k+1)
    add     %r8, %r12               # next B row
    dec     %r13
    jnz     .Lk

.Lscale:
    xor     %eax, %eax
.Lsvec:
    cmp     %rsi, %rax
    jg      .Lstail
    vmovupd (%rbx,%rax), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%rax)      # B[i][j..j+3] *= alpha
    add     $32, %rax
    jmp     .Lsvec
.Lstail:
    cmp     %r8, %rax
    jge     .Lrowdone
    vmovsd  (%rbx,%rax), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%rax)
    add     $8, %rax
    jmp     .Lstail

.Lrowdone:
    add     %r8, %rbx               # next row of B
    inc     %r10
    cmp     %r15, %r10
    jl      .Lrow

    vzeroupper
    pop     %r15
    pop     %r13
    pop     %r12
    pop     %rbx
.Ldone:
    ret

    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
