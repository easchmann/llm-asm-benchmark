# x86-64 AT&T syntax, SysV ABI
# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv

.globl lu
.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.text
.type lu, @function
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movapd .Labsmask(%rip), %xmm5   # abs mask for doubles

    xor %r15, %r15          # ret = 0
    xor %r8, %r8            # k = 0
    xor %r13, %r13          # k*8 = 0  (also byte offset / ipiv index)

    mov %rdi, %r9
    shl $3, %r9              # r9 = n*8 (row stride in bytes)

    mov %rsi, %r12            # r12 = pointer to start of row k

    test %rdi, %rdi
    jle .Ldone                # defensive: n<=0 (not expected per spec)

.Louter_loop:
    # ---- pivot search: maxval = fabs(A[k,k]); p = k ----
    movsd (%r12,%r13), %xmm0
    andpd %xmm5, %xmm0
    mov %r8, %r11              # p = k

    mov %rdi, %rcx
    sub %r8, %rcx
    dec %rcx                   # rcx = n - k - 1
    jle .Lpivot_done

    mov %r12, %r10
    add %r9, %r10               # rowptr_i -> row k+1
    mov %r8, %r14
    inc %r14                    # i = k+1

.Lpivot_loop:
    movsd (%r10,%r13), %xmm1
    andpd %xmm5, %xmm1
    ucomisd %xmm0, %xmm1        # compare candidate vs current max
    jbe .Lpivot_next
    movsd %xmm1, %xmm0
    mov %r14, %r11
.Lpivot_next:
    add %r9, %r10
    inc %r14
    dec %rcx
    jnz .Lpivot_loop

.Lpivot_done:
    mov %r11, (%rdx,%r13)        # ipiv[k] = p

    cmp %r8, %r11
    je .Lskip_swap

    # row_p pointer = A + p*n*8
    mov %r11, %rax
    imul %r9, %rax
    mov %rsi, %r14
    add %rax, %r14

    mov %r12, %r10                # pa = row k
    mov %rdi, %rcx                  # counter = n
.Lswap_loop:
    movq (%r10), %xmm1
    movq (%r14), %xmm2
    movq %xmm2, (%r10)
    movq %xmm1, (%r14)
    add $8, %r10
    add $8, %r14
    dec %rcx
    jnz .Lswap_loop

.Lskip_swap:
    pxor %xmm2, %xmm2
    ucomisd %xmm2, %xmm0          # compare maxval to 0.0
    jne .Ldo_elim

    # maxval == 0: record first zero column, skip elimination
    test %r15, %r15
    jnz .Lcontinue_outer
    lea 1(%r8), %r15
    jmp .Lcontinue_outer

.Ldo_elim:
    mov %rdi, %rbx
    sub %r8, %rbx
    dec %rbx                       # rbx = n - k - 1
    jle .Lcontinue_outer

    movsd (%r12,%r13), %xmm4       # diag = A[k,k] (post-swap)

    mov %r12, %r10
    add %r9, %r10                   # rowptr_i -> row k+1
    mov %rbx, %r11                  # row_count_i

.Lrow_loop:
    movsd (%r10,%r13), %xmm1
    divsd %xmm4, %xmm1
    movsd %xmm1, (%r10,%r13)        # store factor = A[i,k]/diag

    lea 8(%r12,%r13), %rax          # colk = &A[k,k+1]
    lea 8(%r10,%r13), %rcx          # coli = &A[i,k+1]
    mov %rbx, %r14                  # inner column count

.Linner_loop:
    movsd (%rax), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%rcx), %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm3, (%rcx)
    add $8, %rax
    add $8, %rcx
    dec %r14
    jnz .Linner_loop

    add %r9, %r10
    dec %r11
    jnz .Lrow_loop

.Lcontinue_outer:
    add %r9, %r12
    add $8, %r13
    inc %r8
    cmp %rdi, %r8
    jl .Louter_loop

.Ldone:
    mov %r15, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size lu, .-lu
