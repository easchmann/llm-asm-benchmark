# x86-64 AT&T syntax, SysV ABI
# long lu(long n, double *A, long *ipiv)
#
# Computes P A = L U with partial pivoting, in place in A.
# ipiv[k] = row index to swap with row k at step k.
# Returns k+1 for the first k whose pivot is exactly 0 (after the
# trivial no-op interchange that this implies), or 0 if none.

.section .rodata
.align 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.section .text
.globl lu
.type lu,@function
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx        # rbx = n
    mov  %rsi, %r12        # r12 = A
    mov  %rdx, %r13        # r13 = ipiv
    mov  %rbx, %r15
    shl  $3, %r15          # r15 = n*8 = row stride in bytes
    xor  %eax, %eax        # rax = ret = 0
    xor  %r14, %r14        # r14 = k = 0

outer_loop:
    cmp  %rbx, %r14
    jge  done

    # ---------- pivot search: find smallest i>=k with max |A[i][k]| ----------
    mov  %r14, %rcx
    imul %rbx, %rcx
    add  %r14, %rcx
    lea  (%r12,%rcx,8), %r10    # r10 = &A[k*n+k]
    mov  %r10, %r11             # scan pointer
    mov  %r14, %r8              # piv = k
    movsd (%r11), %xmm0
    andpd absmask(%rip), %xmm0  # xmm0 = maxabs

    mov  %r14, %r9
    inc  %r9                    # i = k+1
pivot_loop:
    cmp  %rbx, %r9
    jge  pivot_done
    add  %r15, %r11             # advance to row i, same column
    movsd (%r11), %xmm1
    andpd absmask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe  pivot_skip
    movsd %xmm1, %xmm0
    mov  %r9, %r8                # piv = i
pivot_skip:
    inc  %r9
    jmp  pivot_loop
pivot_done:
    mov  %r8, (%r13,%r14,8)      # ipiv[k] = piv

    # ---------- swap rows k and piv (whole rows) if piv != k ----------
    cmp  %r14, %r8
    je   no_swap
    mov  %r14, %rcx
    imul %rbx, %rcx
    lea  (%r12,%rcx,8), %r10     # rowk base
    mov  %r8, %rcx
    imul %rbx, %rcx
    lea  (%r12,%rcx,8), %r11     # rowp base
    xor  %r9, %r9
swap_loop:
    cmp  %rbx, %r9
    jge  no_swap
    movsd (%r10,%r9,8), %xmm0
    movsd (%r11,%r9,8), %xmm1
    movsd %xmm1, (%r10,%r9,8)
    movsd %xmm0, (%r11,%r9,8)
    inc  %r9
    jmp  swap_loop
no_swap:

    # ---------- check pivot value (after possible swap) ----------
    mov  %r14, %rcx
    imul %rbx, %rcx
    add  %r14, %rcx
    lea  (%r12,%rcx,8), %r10     # r10 = &A[k][k]
    movsd (%r10), %xmm0          # xmm0 = pivval
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne  do_elim

    # pivval == 0: no divide/eliminate, record first such k in ret
    test %rax, %rax
    jnz  next_k
    lea  1(%r14), %rax
    jmp  next_k

do_elim:
    mov  %r14, %r9
    inc  %r9                     # i = k+1
elim_outer:
    cmp  %rbx, %r9
    jge  next_k
    mov  %r9, %rcx
    imul %rbx, %rcx
    lea  (%r12,%rcx,8), %r11     # rowi base (column 0)
    movsd (%r11,%r14,8), %xmm1   # xmm1 = A[i][k]
    divsd %xmm0, %xmm1           # factor = A[i][k] / pivval
    movsd %xmm1, (%r11,%r14,8)   # store factor (L entry)

    mov  %r14, %rdx
    inc  %rdx                    # j = k+1
inner_j:
    cmp  %rbx, %rdx
    jge  elim_inner_done
    movsd (%r11,%rdx,8), %xmm2   # A[i][j]
    mov  %rdx, %r8
    sub  %r14, %r8               # r8 = j - k
    movsd (%r10,%r8,8), %xmm3    # A[k][j]
    mulsd %xmm1, %xmm3           # factor * A[k][j]
    subsd %xmm3, %xmm2
    movsd %xmm2, (%r11,%rdx,8)
    inc  %rdx
    jmp  inner_j
elim_inner_done:
    inc  %r9
    jmp  elim_outer

next_k:
    inc  %r14
    jmp  outer_loop

done:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
.size lu,.-lu
