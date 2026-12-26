.file "lu.s"
.text
.globl lu
.type lu, @function

lu:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save parameters
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # A
    movq    %rdx, %r14          # ipiv

    # Initialize return value to 0
    xorl    %r15d, %r15d

    # k loop (k = 0 to n-1)
    xorl    %ebx, %ebx          # k in rbx

.loop_k:
    cmpq    %r12, %rbx
    jge     .done

    # Find pivot: smallest i >= k with max |A[i*n+k]|
    movq    %rbx, %rcx          # pivot index = k
    movq    %rbx, %rdx          # i = k
    movq    %rbx, %r8           # row index i*n
    imulq   %r12, %r8
    addq    %rbx, %r8           # A[i*n+k] index
    movsd   (%r13,%r8,8), %xmm0 # pivot value
    andpd   .abs_mask(%rip), %xmm0  # absolute value

    leaq    1(%rbx), %r9        # i = k+1
.pivot_loop:
    cmpq    %r12, %r9
    jge     .pivot_found

    # Compute index = i*n+k
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    movsd   (%r13,%rax,8), %xmm1
    andpd   .abs_mask(%rip), %xmm1

    # Compare
    ucomisd %xmm0, %xmm1
    ja      .new_pivot
    jmp     .next_i

.new_pivot:
    movsd   %xmm1, %xmm0
    movq    %r9, %rcx           # update pivot index

.next_i:
    incq    %r9
    jmp     .pivot_loop

.pivot_found:
    # Store pivot  
    movq    %rcx, (%r14,%rbx,8)

    # If pivot index == k, skip interchange
    cmpq    %rbx, %rcx
    je      .no_interchange

    # Interchange rows k and pivot in A
    movq    %rbx, %r8
    imulq   %r12, %r8
    movq    %rcx, %r9
    imulq   %r12, %r9
    # columns j = 0..n-1
    xorl    %eax, %eax          # j

.row_swap:
    cmpq    %r12, %rax
    jge     .no_interchange
    movsd   (%r13,%r8,8), %xmm2
    movsd   (%r13,%r9,8), %xmm3
    movsd   %xmm3, (%r13,%r8,8)
    movsd   %xmm2, (%r13,%r9,8)
    incq    %r8
    incq    %r9
    incq    %rax
    jmp     .row_swap

.no_interchange:
    # Check if pivot is zero (considering original A[k][k] after swap)
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    movsd   (%r13,%rax,8), %xmm4
    testl   $0xFFFFFFFF, %xmm4  # check zero (but may be denormal)
    # Compare with 0.0
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    jp      .pivot_nonzero       # if NaN, treat as not zero
    je      .pivot_zero

.pivot_nonzero:
    # Divide column k below pivot
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    movsd   (%r13,%rax,8), %xmm6 # pivot value

    leaq    1(%rbx), %r9        # i = k+1
.elim_loop_i:
    cmpq    %r12, %r9
    jge     .elim_done

    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    movsd   (%r13,%rax,8), %xmm7 # A[i][k]
    divsd   %xmm6, %xmm7        # L factor
    movsd   %xmm7, (%r13,%rax,8) # store L

    # Update row i: A[i][j] -= L * A[k][j] for j=k+1..n-1
    leaq    1(%rbx), %r8        # j = k+1
    # compute A[i*n+k+1]
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r8, %rax
    # A[k*n+k+1]
    movq    %rbx, %r10
    imulq   %r12, %r10
    addq    %r8, %r10

.update_j:
    cmpq    %r12, %r8
    jge     .next_i_elim

    movsd   (%r13,%r10,8), %xmm10 # A[k][j]
    mulsd   %xmm7, %xmm10
    movsd   (%r13,%rax,8), %xmm11 # A[i][j]
    subsd   %xmm10, %xmm11
    movsd   %xmm11, (%r13,%rax,8)

    incq    %rax
    incq    %r10
    incq    %r8
    jmp     .update_j

.next_i_elim:
    incq    %r9
    jmp     .elim_loop_i

.elim_done:
    # If we had a zero pivot, record it and return k+1
    jmp     .next_k

.pivot_zero:
    # If pivot zero, stop elimination for this k, but mark it
    # Record first zero pivot
    testq   %r15, %r15
    jne     .next_k             # already found one
    leaq    1(%rbx), %r15       # return k+1

.next_k:
    incq    %rbx
    jmp     .loop_k

.done:
    movq    %r15, %rax

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 16
.abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.size lu, .-lu
.section .note.GNU-stack,"",@progbits
