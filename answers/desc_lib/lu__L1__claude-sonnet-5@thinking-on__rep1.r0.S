# x86-64 AT&T syntax, SysV ABI
# long lu(long n, double *A, long *ipiv)
#
# rdi = n, rsi = A, rdx = ipiv
# returns info in rax

.text
.globl lu
.type lu,@function
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = A
    mov %rdx, %r14          # r14 = ipiv
    xor %rbx, %rbx          # rbx = info = 0
    xor %r15, %r15          # r15 = k = 0

    mov %r12, %r9
    shl $3, %r9             # r9 = n*8  (row stride in bytes)

    mov $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, %xmm15       # xmm15 = abs mask (low 64 bits)

k_loop:
    cmp %r12, %r15
    jge end_loop

    mov %r15, %r10
    imul %r9, %r10          # r10 = k*n*8
    lea (%r13,%r10), %r8    # r8 = &A[k*n]   (row k pointer)
    mov %r15, %r11
    shl $3, %r11            # r11 = k*8

    mov %r15, %rcx          # rcx = p = k
    movsd (%r8,%r11), %xmm0
    andpd %xmm15, %xmm0
    movsd %xmm0, %xmm1      # xmm1 = maxval = |A[k][k]|

    lea 1(%r15), %rdi       # rdi = i = k+1
pivot_loop:
    cmp %r12, %rdi
    jge pivot_done
    mov %rdi, %rsi
    imul %r9, %rsi
    add %r13, %rsi          # rsi = &A[i*n]
    movsd (%rsi,%r11), %xmm0
    andpd %xmm15, %xmm0
    ucomisd %xmm1, %xmm0
    jbe pivot_skip
    movsd %xmm0, %xmm1
    mov %rdi, %rcx
pivot_skip:
    inc %rdi
    jmp pivot_loop
pivot_done:

    mov %rcx, (%r14,%r15,8) # ipiv[k] = p

    mov %rcx, %rsi
    imul %r9, %rsi
    add %r13, %rsi           # rsi = &A[p*n]
    movsd (%rsi,%r11), %xmm0 # A[p][k]
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jne pivot_nonzero

    test %rbx, %rbx
    jnz after_pivot
    lea 1(%r15), %rbx
    jmp after_pivot

pivot_nonzero:
    xor %rdx, %rdx
swap_loop:
    cmp %r12, %rdx
    jge swap_done
    mov %rdx, %rax
    shl $3, %rax
    movsd (%r8,%rax), %xmm3
    movsd (%rsi,%rax), %xmm4
    movsd %xmm4, (%r8,%rax)
    movsd %xmm3, (%rsi,%rax)
    inc %rdx
    jmp swap_loop
swap_done:

    movsd (%r8,%r11), %xmm5   # A[k][k] (post-swap)
    lea 1(%r15), %rdi
div_loop:
    cmp %r12, %rdi
    jge div_done
    mov %rdi, %rsi
    imul %r9, %rsi
    add %r13, %rsi
    movsd (%rsi,%r11), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, (%rsi,%r11)
    inc %rdi
    jmp div_loop
div_done:

after_pivot:
    lea 1(%r15), %rdi         # i = k+1
elim_i_loop:
    cmp %r12, %rdi
    jge elim_i_done
    mov %rdi, %rsi
    imul %r9, %rsi
    add %r13, %rsi             # rsi = &A[i*n]
    movsd (%rsi,%r11), %xmm7   # aik = A[i][k]

    lea 1(%r15), %rdx          # j = k+1
elim_j_loop:
    cmp %r12, %rdx
    jge elim_j_done
    mov %rdx, %rax
    shl $3, %rax
    movsd (%rsi,%rax), %xmm0   # A[i][j]
    movsd (%r8,%rax), %xmm1    # A[k][j]
    mulsd %xmm7, %xmm1         # A[k][j]*aik
    subsd %xmm1, %xmm0         # A[i][j] - A[k][j]*aik
    movsd %xmm0, (%rsi,%rax)
    inc %rdx
    jmp elim_j_loop
elim_j_done:
    inc %rdi
    jmp elim_i_loop
elim_i_done:

    inc %r15
    jmp k_loop

end_loop:
    mov %rbx, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size lu, .-lu
