.text
.globl lu
.type lu,@function

# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %r15        # n
    movq %rsi, %r14        # A
    movq %rdx, %r13        # ipiv
    xor %r12, %r12         # result (0 = success), stored as k+1 if found
    xor %rbp, %rbp         # rbp = k (current step)

    testq %r15, %r15
    jle .Ldone

.Lkloop:
    cmpq %r15, %rbp
    jge .Ldone

    # find pivot: row i in [k, n) with max |A[i*n+k]|
    # base ptr for column k: A + k*n + k  (row k, col k)
    movq %rbp, %rax
    imulq %r15, %rax
    addq %rbp, %rax
    leaq (%r14,%rax,8), %rbx   # rbx = &A[k*n+k]

    movq %rbp, %r8             # r8 = current row i = k
    movq %rbp, %r9             # r9 = best row = k
    movsd (%rbx), %xmm0
    # abs value in xmm0
    movapd %xmm0, %xmm1
    movsd .Lsignmask(%rip), %xmm2
    andpd %xmm2, %xmm1         # xmm1 = |A[k,k]|  (best max so far)

    movq %rbx, %r10             # r10 = pointer to A[i*n+k], starts at row k
    movq %r15, %r11
    salq $3, %r11               # r11 = n*8 (row stride in bytes)

    incq %r8
    addq %r11, %r10
.Lpivscan:
    cmpq %r15, %r8
    jge .Lpivdone
    movsd (%r10), %xmm3
    movapd %xmm3, %xmm4
    andpd %xmm2, %xmm4          # abs
    ucomisd %xmm1, %xmm4
    jbe .Lpivscan_next
    movapd %xmm4, %xmm1
    movq %r8, %r9
.Lpivscan_next:
    addq %r11, %r10
    incq %r8
    jmp .Lpivscan
.Lpivdone:

    # store ipiv[k] = r9
    movq %r9, (%r13,%rbp,8)

    # swap rows k and r9 if different
    cmpq %rbp, %r9
    je .Lnoswap
    # row k ptr: A + k*n
    movq %rbp, %rax
    imulq %r15, %rax
    leaq (%r14,%rax,8), %rcx    # row k base
    movq %r9, %rax
    imulq %r15, %rax
    leaq (%r14,%rax,8), %rdx    # row r9 base

    xor %r8, %r8                # column index j
.Lswaploop:
    cmpq %r15, %r8
    jge .Lnoswap
    movsd (%rcx,%r8,8), %xmm0
    movsd (%rdx,%r8,8), %xmm1
    movsd %xmm1, (%rcx,%r8,8)
    movsd %xmm0, (%rdx,%r8,8)
    incq %r8
    jmp .Lswaploop
.Lnoswap:

    # check pivot value at A[k*n+k] (rbx points there, after swap it's correct since
    # rbx = &A[k*n+k] which is row k, col k - still valid pointer, value updated by swap)
    movsd (%rbx), %xmm0
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm0
    jne .Lpivot_nonzero

    # pivot is zero: record first failure, don't divide/update, move to next column
    testq %r12, %r12
    jnz .Lskip_record
    movq %rbp, %r12
    incq %r12
.Lskip_record:
    jmp .Lnext_k

.Lpivot_nonzero:
    # divide column below pivot: for i in [k+1, n): A[i*n+k] /= pivot
    movq %rbp, %r8
    incq %r8
    movq %rbx, %r10
    addq %r11, %r10              # start at row k+1, col k
.Ldivloop:
    cmpq %r15, %r8
    jge .Ldivdone
    movsd (%r10), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r10)
    addq %r11, %r10
    incq %r8
    jmp .Ldivloop
.Ldivdone:

    # rank-1 update: for i in [k+1, n): for j in [k+1, n):
    #   A[i,j] -= A[i,k] * A[k,j]
    # row k pointer (for A[k,j])
    movq %rbp, %rax
    imulq %r15, %rax
    leaq (%r14,%rax,8), %rcx     # row k base, A[k,*]

    movq %rbp, %r8
    incq %r8                     # i = k+1

    # pointer to A[i,k] start
    movq %rbx, %r9
    addq %r11, %r9

.Lupdate_rowloop:
    cmpq %r15, %r8
    jge .Lupdate_done

    movsd (%r9), %xmm6           # A[i,k]
    # row i pointer
    movq %r8, %rax
    imulq %r15, %rax
    leaq (%r14,%rax,8), %rdx     # row i base

    movq %rbp, %r10
    incq %r10                     # j = k+1
.Lupdate_colloop:
    cmpq %r15, %r10
    jge .Lupdate_colend
    movsd (%rcx,%r10,8), %xmm2   # A[k,j]
    mulsd %xmm6, %xmm2           # A[i,k]*A[k,j]
    movsd (%rdx,%r10,8), %xmm3   # A[i,j]
    subsd %xmm2, %xmm3
    movsd %xmm3, (%rdx,%r10,8)
    incq %r10
    jmp .Lupdate_colloop
.Lupdate_colend:

    addq %r11, %r9
    incq %r8
    jmp .Lupdate_rowloop
.Lupdate_done:

.Lnext_k:
    incq %rbp
    jmp .Lkloop

.Ldone:
    movq %r12, %rax

    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 16
.Lsignmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
