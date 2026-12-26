.section .rodata
.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

.text
.globl lu
.type lu,@function
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r15      # n
    mov %rsi, %r14      # A
    mov %rdx, %r13      # ipiv
    xor %r12, %r12      # result = 0
    xor %rbx, %rbx      # k = 0

    mov %r15, %r11
    shl $3, %r11        # rowBytes = n * 8

.Lk_loop:
    cmp %r15, %rbx
    jge .Lafter_loop

    # rowK = A + k*rowBytes
    mov %rbx, %rax
    imul %r11, %rax
    add %r14, %rax
    mov %rax, %r9        # r9 = rowK pointer (persistent this iteration)

    lea (%r9,%rbx,8), %rcx   # rcx = &A[k][k]

    # ---- pivot search ----
    mov %rbx, %r8             # best_row = k
    movsd (%rcx), %xmm0
    andpd .Labsmask(%rip), %xmm0   # best_val = |A[k][k]|

    mov %r9, %rsi              # scanning row pointer, start at rowK
    lea 1(%rbx), %r10          # i = k+1

.Lpivot_loop:
    cmp %r15, %r10
    jge .Lpivot_done
    add %r11, %rsi             # advance to row i
    movsd (%rsi,%rbx,8), %xmm1    # A[i][k]
    andpd .Labsmask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lpivot_skip
    movapd %xmm1, %xmm0
    mov %r10, %r8
.Lpivot_skip:
    inc %r10
    jmp .Lpivot_loop
.Lpivot_done:

    # store ipiv[k] = p
    mov %r8, (%r13,%rbx,8)

    # swap rows k and p if p != k
    cmp %r8, %rbx
    je .Lno_swap

    mov %r8, %rdx
    imul %r11, %rdx
    add %r14, %rdx             # rdx = rowP pointer

    xor %rdi, %rdi              # j = 0
.Lswap_loop:
    cmp %r15, %rdi
    jge .Lswap_done
    movsd (%r9,%rdi,8), %xmm2
    movsd (%rdx,%rdi,8), %xmm3
    movsd %xmm3, (%r9,%rdi,8)
    movsd %xmm2, (%rdx,%rdi,8)
    inc %rdi
    jmp .Lswap_loop
.Lswap_done:
.Lno_swap:

    # check if pivot magnitude is zero
    xorpd %xmm4, %xmm4
    ucomisd %xmm4, %xmm0
    je .Lskip_elim

    # reload actual (signed) diagonal value after possible swap
    lea (%r9,%rbx,8), %rcx
    movsd (%rcx), %xmm0

    mov %r9, %rsi               # rsi = rowK pointer (row k, for reading)
    mov %r9, %rdi
    add %r11, %rdi               # rowI = rowK + rowBytes (i = k+1)
    lea 1(%rbx), %r10            # i = k+1

.Lelim_i_loop:
    cmp %r15, %r10
    jge .Lelim_done

    movsd (%rdi,%rbx,8), %xmm1     # A[i][k]
    divsd %xmm0, %xmm1              # factor
    movsd %xmm1, (%rdi,%rbx,8)      # store L entry

    lea 1(%rbx), %rdx               # j = k+1
.Lelim_j_loop:
    cmp %r15, %rdx
    jge .Lelim_j_done
    movsd (%rsi,%rdx,8), %xmm2      # A[k][j]
    mulsd %xmm1, %xmm2
    movsd (%rdi,%rdx,8), %xmm3      # A[i][j]
    subsd %xmm2, %xmm3
    movsd %xmm3, (%rdi,%rdx,8)
    inc %rdx
    jmp .Lelim_j_loop
.Lelim_j_done:

    add %r11, %rdi
    inc %r10
    jmp .Lelim_i_loop
.Lelim_done:
    jmp .Lnext_k

.Lskip_elim:
    cmp $0, %r12
    jne .Lnext_k
    lea 1(%rbx), %r12

.Lnext_k:
    inc %rbx
    jmp .Lk_loop

.Lafter_loop:
    mov %r12, %rax

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size lu, .-lu
