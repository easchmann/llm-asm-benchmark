/* x86-64 GNU assembler (AT&T syntax), SysV Linux calling convention.
 *
 * long lu(long n, double *A, long *ipiv)
 *
 * LU decomposition with partial pivoting, as specified:
 *   info <- 0
 *   for k in 0..n-1:
 *     p <- smallest row index i>=k with |A[i][k]| largest
 *     ipiv[k] <- p
 *     if A[p][k] != 0:
 *        swap rows k,p ; for i>k: A[i][k] /= A[k][k]
 *     else if info==0: info <- k+1
 *     for i>k, j>k: A[i][j] -= A[i][k]*A[k][j]
 *   return info
 */

    .text
    .globl lu
    .type lu,@function
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # n
    mov %rsi, %r13      # A
    mov %rdx, %r14      # ipiv
    xor %r15, %r15      # info = 0

    movabs $0x7fffffffffffffff, %rax
    movq   %rax, %xmm15
    punpcklqdq %xmm15, %xmm15   # xmm15 = {absmask, absmask}

    xor %rbx, %rbx      # k = 0
    xor %r8,  %r8       # krow = k*n

.Louter:
    cmp %r12, %rbx
    jge .Ldone

    # ---------------- find pivot ----------------
    mov %rbx, %r11              # p = k
    lea (%r8,%rbx,1), %rax
    lea (%r13,%rax,8), %rcx
    movsd (%rcx), %xmm0
    andpd %xmm15, %xmm0         # maxval = |A[k][k]|

    lea 1(%rbx), %r9             # i = k+1
    lea (%r8,%r12,1), %r10        # irow = (k+1)*n
.Lpivot_loop:
    cmp %r12, %r9
    jge .Lpivot_done
    lea (%r10,%rbx,1), %rax
    lea (%r13,%rax,8), %rdx
    movsd (%rdx), %xmm1
    andpd %xmm15, %xmm1
    ucomisd %xmm0, %xmm1          # compare xmm1 vs xmm0
    jbe .Lpivot_next
    movapd %xmm1, %xmm0
    mov %r9, %r11
.Lpivot_next:
    inc %r9
    add %r12, %r10
    jmp .Lpivot_loop
.Lpivot_done:

    mov %r11, (%r14,%rbx,8)       # ipiv[k] = p

    mov %r11, %rax
    imul %r12, %rax               # rax = p*n
    mov %rax, %r10                 # prow = p*n
    add %rbx, %rax
    lea (%r13,%rax,8), %rcx
    movsd (%rcx), %xmm2            # A[p][k]
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    je .Lzero_pivot

    # ---------------- swap rows k and p ----------------
    mov %r8, %rdi
    mov %r10, %rsi
    xor %rdx, %rdx
.Lswap_loop:
    cmp %r12, %rdx
    jge .Lswap_done
    lea (%rdi,%rdx,1), %rax
    lea (%r13,%rax,8), %rax
    lea (%rsi,%rdx,1), %rcx
    lea (%r13,%rcx,8), %rcx
    movsd (%rax), %xmm4
    movsd (%rcx), %xmm5
    movsd %xmm5, (%rax)
    movsd %xmm4, (%rcx)
    inc %rdx
    jmp .Lswap_loop
.Lswap_done:

    # ---------------- scale column k ----------------
    lea (%r8,%rbx,1), %rax
    lea (%r13,%rax,8), %rax
    movsd (%rax), %xmm6            # pivot value A[k][k]

    mov %r8, %r10
    add %r12, %r10                  # irow = (k+1)*n
    lea 1(%rbx), %r9
.Lscale_loop:
    cmp %r12, %r9
    jge .Lscale_done
    lea (%r10,%rbx,1), %rax
    lea (%r13,%rax,8), %rax
    movsd (%rax), %xmm7
    divsd %xmm6, %xmm7
    movsd %xmm7, (%rax)
    inc %r9
    add %r12, %r10
    jmp .Lscale_loop
.Lscale_done:
    jmp .Lupdate

.Lzero_pivot:
    test %r15, %r15
    jnz .Lupdate
    lea 1(%rbx), %r15

.Lupdate:
    # ---------------- trailing update ----------------
    lea 1(%rbx), %r9                # i = k+1
    mov %r8, %r10
    add %r12, %r10                   # irow = (k+1)*n
.Lupdate_i:
    cmp %r12, %r9
    jge .Lupdate_i_done

    lea (%r10,%rbx,1), %rax
    lea (%r13,%rax,8), %rax
    movsd (%rax), %xmm8              # A[i][k]

    lea 1(%rbx), %rdx                 # j = k+1
.Lupdate_j:
    cmp %r12, %rdx
    jge .Lupdate_j_done

    lea (%r10,%rdx,1), %rax
    lea (%r13,%rax,8), %rax           # &A[i][j]
    lea (%r8,%rdx,1), %rcx
    lea (%r13,%rcx,8), %rcx            # &A[k][j]

    movsd (%rax), %xmm9                # A[i][j]
    movsd (%rcx), %xmm10                # A[k][j]
    mulsd %xmm8, %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm9, (%rax)

    inc %rdx
    jmp .Lupdate_j
.Lupdate_j_done:

    inc %r9
    add %r12, %r10
    jmp .Lupdate_i
.Lupdate_i_done:

    inc %rbx
    add %r12, %r8
    jmp .Louter

.Ldone:
    mov %r15, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size lu, .-lu
