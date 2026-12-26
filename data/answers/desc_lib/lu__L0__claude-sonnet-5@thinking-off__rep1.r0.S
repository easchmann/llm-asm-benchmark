# long lu(long n, double *A, long *ipiv)
#
# rdi = n, rsi = A, rdx = ipiv
#
# Registers used throughout:
#   r12 = n
#   r13 = A
#   r14 = ipiv
#   r15 = info
#   rbx = k
# mask used for fabs: and with 0x7fffffffffffffff

.text
.globl lu
.type lu,@function
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov %rdi, %r12          # n
    mov %rsi, %r13          # A
    mov %rdx, %r14          # ipiv
    xor %r15, %r15          # info = 0

    test %r12, %r12
    jle .Ldone

    # mask for fabs in xmm
    sub $16, %rsp
    movq $0x7fffffffffffffff, %rax
    mov %rax, (%rsp)
    mov %rax, 8(%rsp)
    movdqu (%rsp), %xmm15    # xmm15 = abs mask (64-bit lanes both same)
    add $16, %rsp

    xor %rbx, %rbx           # k = 0

.Lkloop:
    cmp %rbx, %r12
    jle .Lkdone

    # p = k
    mov %rbx, %rbp           # p = k

    # row base for k: A + k*n  (in elements)
    mov %rbx, %rax
    imul %r12, %rax          # k*n
    add %rbx, %rax           # k*n + k
    lea (%r13,%rax,8), %rcx  # address of A[k*n+k]
    movsd (%rcx), %xmm0
    andpd %xmm15, %xmm0      # fabs(A[p*n+k]) current best

    # i loop from k+1 to n-1
    lea 1(%rbx), %rsi        # i = k+1
    # address of A[i*n+k]: start at A[(k+1)*n+k]
    mov %rsi, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %rdx  # pointer to A[i*n+k]

.Lifind:
    cmp %rsi, %r12
    jle .Lifinddone
    movsd (%rdx), %xmm1
    andpd %xmm15, %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lifind_next
    movapd %xmm1, %xmm0
    mov %rsi, %rbp
.Lifind_next:
    inc %rsi
    lea (%rdx,%r12,8), %rdx  # advance by n elements
    jmp .Lifind
.Lifinddone:

    # ipiv[k] = p
    mov %rbp, (%r14,%rbx,8)

    # compute address of A[p*n+k]
    mov %rbp, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %rcx  # &A[p*n+k]
    movsd (%rcx), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lsingular

    # if p != k, swap rows k and p (full rows, n elements)
    cmp %rbp, %rbx
    je .Lnoswap

    # row k base elements: k*n ; row p base elements: p*n
    mov %rbx, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %r8   # &A[k*n+0]
    mov %rbp, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %r9   # &A[p*n+0]

    xor %rdi, %rdi           # j = 0
.Lswaploop:
    cmp %rdi, %r12
    jle .Lswapdone
    movsd (%r8,%rdi,8), %xmm2
    movsd (%r9,%rdi,8), %xmm3
    movsd %xmm3, (%r8,%rdi,8)
    movsd %xmm2, (%r9,%rdi,8)
    inc %rdi
    jmp .Lswaploop
.Lswapdone:

.Lnoswap:
    # A[k*n+k] pivot value
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %r10  # &A[k*n+k]
    movsd (%r10), %xmm4      # pivot value

    # for i = k+1 to n-1: A[i*n+k] /= pivot
    lea 1(%rbx), %rsi
    mov %rsi, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %rdx  # &A[i*n+k]
.Ldivloop:
    cmp %rsi, %r12
    jle .Ldivdone
    movsd (%rdx), %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, (%rdx)
    inc %rsi
    lea (%rdx,%r12,8), %rdx
    jmp .Ldivloop
.Ldivdone:
    jmp .Lupdate

.Lsingular:
    test %r15, %r15
    jnz .Lupdate
    lea 1(%rbx), %r15        # info = k+1

.Lupdate:
    # for i = k+1..n-1: for j = k+1..n-1: A[i*n+j] -= A[i*n+k]*A[k*n+j]
    lea 1(%rbx), %rsi        # i = k+1

    # k row base address for A[k*n + (k+1)]
    mov %rbx, %r11
    imul %r12, %r11
    add %rbx, %r11
    inc %r11                 # index of A[k*n + k+1]
    lea (%r13,%r11,8), %r9   # pointer to row k starting at col k+1 (fixed, used per i)

.Liloop2:
    cmp %rsi, %r12
    jle .Liloop2done

    # &A[i*n+k]
    mov %rsi, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %rcx
    movsd (%rcx), %xmm6       # A[i*n+k]  (scalar multiplier)

    # &A[i*n + k+1]
    lea 8(%rcx), %r8          # pointer to A[i*n + k+1]

    mov %r9, %rdx             # pointer into row k, col k+1 onward
    mov %r8, %rdi             # pointer into row i, col k+1 onward

    lea 1(%rbx), %rcx         # j = k+1
    mov %r12, %r10
    sub %rcx, %r10            # remaining count = n - (k+1)

    # broadcast multiplier into xmm for AVX use
    vmovddup %xmm6, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # ymm0 = [m,m,m,m]

    mov %r10, %r11            # loop counter copy
.Ljloop_avx:
    cmp $4, %r11
    jl .Ljloop_tail
    vmovupd (%rdx), %ymm1      # A[k*n+j..j+3]
    vmovupd (%rdi), %ymm2      # A[i*n+j..j+3]
    vmulpd %ymm0, %ymm1, %ymm3
    vsubpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    add $32, %rdx
    add $32, %rdi
    sub $4, %r11
    jmp .Ljloop_avx
.Ljloop_tail:
    test %r11, %r11
    jz .Ljloop_done
.Ljloop_scalar:
    movsd (%rdx), %xmm1
    movsd (%rdi), %xmm2
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm2
    movsd %xmm2, (%rdi)
    add $8, %rdx
    add $8, %rdi
    dec %r11
    jnz .Ljloop_scalar
.Ljloop_done:

    inc %rsi
    jmp .Liloop2

.Liloop2done:

    inc %rbx
    jmp .Lkloop

.Lkdone:
.Ldone:
    mov %r15, %rax

    vzeroupper
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size lu,.-lu
