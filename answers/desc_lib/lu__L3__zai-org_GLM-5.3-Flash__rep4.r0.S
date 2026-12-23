# long lu(long n, double *A, long *ipiv)
# LU factorisation with partial pivoting, row-major, in place.
# GNU assembler, AT&T syntax, System V x86-64.
#
# Register use:
#   r8  = n          r9  = A          r10 = ipiv       r11 = k
#   rbx = return value (k+1 of first zero-pivot column, else 0)
#   r12 = pivot row index p
#   r13 = &A[k][0]   r14 = &A[i][0]   r15 = best magnitude (bits << 1)
#   rax, rcx, rdx, xmm0..xmm4 scratch

    .text
    .globl lu
    .type  lu, @function
    .align 16
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r8              # n
    mov  %rsi, %r9              # A
    mov  %rdx, %r10             # ipiv
    xor  %r11d, %r11d           # k = 0
    xor  %ebx, %ebx             # result = 0 (none found yet)

.Lloop_k:
    cmp  %r8, %r11
    jae  .Ldone                 # k >= n -> finished

    # r13 = A + k*n  (row k base)
    mov  %r11, %rax
    imul %r8, %rax
    lea  (%r9,%rax,8), %r13

    # --- find pivot row p in [k, n-1] with max |A[i][k]| (first max kept) ---
    mov  %r11, %r12             # p = k
    movsd (%r13,%r11,8), %xmm0
    movq %xmm0, %rax
    shl  $1, %rax               # clear sign bit: |x| ordering == bits<<1 ordering
    mov  %rax, %r15             # best magnitude
    lea  1(%r11), %rax          # i = k+1
.Lpiv_search:
    cmp  %r8, %rax
    jae  .Lpiv_done
    mov  %rax, %rdx
    imul %r8, %rdx
    lea  (%r9,%rdx,8), %rdx     # &A[i][0]
    movsd (%rdx,%r11,8), %xmm0  # A[i][k]
    movq %xmm0, %rdx
    shl  $1, %rdx
    cmp  %r15, %rdx
    jbe  .Lpiv_next             # not strictly greater -> keep first max
    mov  %rdx, %r15
    mov  %rax, %r12
.Lpiv_next:
    inc  %rax
    jmp  .Lpiv_search
.Lpiv_done:

    # ipiv[k] = p
    mov  %r12, (%r10,%r11,8)

    # --- swap rows k and p over full length n (if p != k) ---
    cmp  %r11, %r12
    je   .Lno_swap
    mov  %r12, %rax
    imul %r8, %rax
    lea  (%r9,%rax,8), %r14     # row p base
    xor  %ecx, %ecx             # j = 0
.Lswap4:                        # 4 doubles at a time (AVX)
    lea  4(%rcx), %rdx
    cmp  %r8, %rdx
    ja   .Lswap2
    vmovupd (%r13,%rcx,8), %ymm0
    vmovupd (%r14,%rcx,8), %ymm1
    vmovupd %ymm1, (%r13,%rcx,8)
    vmovupd %ymm0, (%r14,%rcx,8)
    add  $4, %rcx
    jmp  .Lswap4
.Lswap2:                        # 2 doubles at a time (SSE2)
    lea  2(%rcx), %rdx
    cmp  %r8, %rdx
    ja   .Lswap1
    movupd (%r13,%rcx,8), %xmm0
    movupd (%r14,%rcx,8), %xmm1
    movupd %xmm1, (%r13,%rcx,8)
    movupd %xmm0, (%r14,%rcx,8)
    add  $2, %rcx
    jmp  .Lswap2
.Lswap1:                        # scalar tail
    cmp  %r8, %rcx
    jae  .Lno_swap
    movsd (%r13,%rcx,8), %xmm0
    movsd (%r14,%rcx,8), %xmm1
    movsd %xmm1, (%r13,%rcx,8)
    movsd %xmm0, (%r14,%rcx,8)
    inc  %rcx
    jmp  .Lswap1
.Lno_swap:

    # --- pivot A[k][k] == 0 ? ---
    movsd (%r13,%r11,8), %xmm0
    vxorps %xmm1, %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne  .Lelim
    jp  .Lelim                  # unordered (NaN) treated as nonzero pivot
    test %rbx, %rbx             # first zero-pivot column?
    jnz  .Lnext_k
    lea  1(%r11), %rbx          # result = k + 1
    jmp  .Lnext_k

.Lelim:
    movsd %xmm0, %xmm1          # xmm1 = pivot

    # --- divide A[i][k] by pivot for i = k+1..n-1 ---
    lea  1(%r11), %rax
.Ldiv_loop:
    cmp  %r8, %rax
    jae  .Ldiv_done
    mov  %rax, %rdx
    imul %r8, %rdx
    lea  (%r9,%rdx,8), %rdx     # &A[i][0]
    movsd (%rdx,%r11,8), %xmm0
    divsd %xmm1, %xmm0          # quotient
    movsd %xmm0, (%rdx,%r11,8)
    inc  %rax
    jmp  .Ldiv_loop
.Ldiv_done:

    # --- for each row i = k+1..n-1: row_i(j>k) -= A[i][k] * row_k(j>k) ---
    lea  1(%r11), %rax
.Lelim_row:
    cmp  %r8, %rax
    jae  .Lrow_done
    mov  %rax, %rdx
    imul %r8, %rdx
    lea  (%r9,%rdx,8), %r14     # &A[i][0]
    vbroadcastsd (%r14,%r11,8), %ymm2   # f broadcast to 4 lanes (AVX)
    movsd (%r14,%r11,8), %xmm3          # f scalar for small tails
    movaps %xmm3, %xmm4
    unpcklpd %xmm4, %xmm4               # [f, f] for 2-wide tail
    lea  1(%r11), %rcx                  # j = k+1
.Lelim4:                                # 4 doubles at a time (AVX)
    lea  4(%rcx), %rdx
    cmp  %r8, %rdx
    ja   .Lelim2
    vmovupd (%r13,%rcx,8), %ymm0        # pivot row values
    vmulpd %ymm2, %ymm0, %ymm0          # f * row_k
    vmovupd (%r14,%rcx,8), %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rcx,8)
    add  $4, %rcx
    jmp  .Lelim4
.Lelim2:                                # 2 doubles at a time (SSE2)
    lea  2(%rcx), %rdx
    cmp  %r8, %rdx
    ja   .Lelim1
    movupd (%r13,%rcx,8), %xmm0
    mulpd  %xmm4, %xmm0
    movupd (%r14,%rcx,8), %xmm1
    subpd  %xmm0, %xmm1
    movupd %xmm1, (%r14,%rcx,8)
    add  $2, %rcx
    jmp  .Lelim2
.Lelim1:                                # scalar tail
    cmp  %r8, %rcx
    jae  .Lelim_row_next
    movsd (%r13,%rcx,8), %xmm0
    mulsd %xmm3, %xmm0
    movsd (%r14,%rcx,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r14,%rcx,8)
    inc  %rcx
    jmp  .Lelim1
.Lelim_row_next:
    inc  %rax
    jmp  .Lelim_row
.Lrow_done:

.Lnext_k:
    inc  %r11
    jmp  .Lloop_k

.Ldone:
    mov  %rbx, %rax
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size lu, .-lu
