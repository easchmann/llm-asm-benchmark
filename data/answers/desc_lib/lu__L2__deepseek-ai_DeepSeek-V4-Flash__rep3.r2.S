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

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # A
    movq    %rdx, %r14          # ipiv

    xorl    %r15d, %r15d        # return value

    xorl    %ebx, %ebx          # k

.loop_k:
    cmpq    %r12, %rbx
    jge     .done

    # Find pivot: smallest i >= k with max |A[i*n+k]|
    movq    %rbx, %rcx          # pivot index
    movq    %rbx, %rdx          # i
    movq    %rbx, %r8
    imulq   %r12, %r8
    addq    %rbx, %r8           # index A[k*n+k]
    movsd   (%r13,%r8,8), %xmm0
    andpd   .abs_mask(%rip), %xmm0

    leaq    1(%rbx), %r9        # i = k+1
.pivot_loop:
    cmpq    %r12, %r9
    jge     .pivot_found

    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    movsd   (%r13,%rax,8), %xmm1
    andpd   .abs_mask(%rip), %xmm1

    ucomisd %xmm0, %xmm1
    ja      .new_pivot
    jmp     .next_i

.new_pivot:
    movsd   %xmm1, %xmm0
    movq    %r9, %rcx

.next_i:
    incq    %r9
    jmp     .pivot_loop

.pivot_found:
    movq    %rcx, (%r14,%rbx,8)

    cmpq    %rbx, %rcx
    je      .no_interchange

    movq    %rbx, %r8
    imulq   %r12, %r8
    movq    %rcx, %r9
    imulq   %r12, %r9
    xorl    %eax, %eax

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
    # Check pivot value
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    movsd   (%r13,%rax,8), %xmm4
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    jp      .pivot_nonzero
    je      .pivot_zero

.pivot_nonzero:
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    movsd   (%r13,%rax,8), %xmm6

    leaq    1(%rbx), %r9
.elim_loop_i:
    cmpq    %r12, %r9
    jge     .elim_done

    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    movsd   (%r13,%rax,8), %xmm7
    divsd   %xmm6, %xmm7
    movsd   %xmm7, (%r13,%rax,8)

    leaq    1(%rbx), %r8
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r8, %rax
    movq    %rbx, %r10
    imulq   %r12, %r10
    addq    %r8, %r10

.update_j:
    cmpq    %r12, %r8
    jge     .next_i_elim

    movsd   (%r13,%r10,8), %xmm10
    mulsd   %xmm7, %xmm10
    movsd   (%r13,%rax,8), %xmm11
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
    jmp     .next_k

.pivot_zero:
    testq   %r15, %r15
    jne     .next_k
    leaq    1(%rbx), %r15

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
.size lu, .-lu

.section .rodata
.align 16
.abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.section .note.GNU-stack,"",@progbits
