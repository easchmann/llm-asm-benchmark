    .text
    .globl lu
lu:
    # rdi = n, rsi = A, rdx = ipiv
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp        # align stack

    movq  %rdi, %r15      # n
    movq  %rsi, %r14      # A
    movq  %rdx, %r13      # ipiv

    xorl  %r12d, %r12d    # k = 0 (0-based)
    movq  $0, %rax        # will hold return value: first_pivot_fail+1 or 0

loop_k:
    cmpq  %r15, %r12
    jge   done

    # find pivot in column k: max |A[i*n + k]| for i>=k
    movq  %r12, %rbx      # i = k
    movq  %r12, %rcx      # best_i = k
    # load A[k*n + k]
    movq  %r12, %rax
    imulq %r15, %rax
    addq  %r12, %rax
    leaq  (%r14,%rax,8), %r8  # ptr to A[k,k]
    movsd (%r8), %xmm0
    andpd  .Lsign_bit(%rip), %xmm0
    # keep in xmm0: current max value (abs)

    incq  %rbx             # i = k+1
pivot_search:
    cmpq  %r15, %rbx
    jge   pivot_found

    movq  %rbx, %rax
    imulq %r15, %rax
    addq  %r12, %rax
    leaq  (%r14,%rax,8), %r9
    movsd (%r9), %xmm1
    andpd  .Lsign_bit(%rip), %xmm1
    comisd %xmm0, %xmm1
    jbe   next_i          # if current <= max, skip

    # update max
    movapd %xmm1, %xmm0
    movq  %rbx, %rcx      # best_i
next_i:
    incq  %rbx
    jmp   pivot_search

pivot_found:
    # store ipiv[k] = best_i (0-based)
    movq  %rcx, (%r13,%r12,8)

    # if best_i != k, swap rows k and best_i
    cmpq  %r12, %rcx
    je    pivot_zero_check

    # swap rows
    movq  %r12, %rax
    imulq %r15, %rax
    leaq  (%r14,%rax,8), %r8    # A[k,0]
    movq  %rcx, %rax
    imulq %r15, %rax
    leaq  (%r14,%rax,8), %r9    # A[best_i,0]
    xorl  %r10d, %r10d
row_swap_loop:
    cmpq  %r15, %r10
    jge   row_swap_done
    movsd (%r8,%r10,8), %xmm2
    movsd (%r9,%r10,8), %xmm3
    movsd %xmm3, (%r8,%r10,8)
    movsd %xmm2, (%r9,%r10,8)
    incq  %r10
    jmp   row_swap_loop
row_swap_done:

pivot_zero_check:
    # check if A[k,k] == 0 after swap
    movq  %r12, %rax
    imulq %r15, %rax
    addq  %r12, %rax
    leaq  (%r14,%rax,8), %r8
    movsd (%r8), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je    pivot_zero

    # compute multipliers for rows i>k
    movq  %r12, %rbx      # i=k+1
elim_loop:
    cmpq  %r15, %rbx
    jge   next_k

    movq  %rbx, %rax
    imulq %r15, %rax
    addq  %r12, %rax
    leaq  (%r14,%rax,8), %r9   # ptr A[i,k]
    movsd (%r9), %xmm1
    divsd %xmm0, %xmm1         # factor = A[i,k] / A[k,k]
    movsd %xmm1, (%r9)         # store L[i,k]

    # update row i: A[i,j] -= factor * A[k,j] for j=k+1..n-1
    movq  %r12, %r10           # j=k+1 (but we already stored L)
    incq  %r10
update_j:
    cmpq  %r15, %r10
    jge   elim_next_i

    movq  %rbx, %rax
    imulq %r15, %rax
    addq  %r10, %rax
    leaq  (%r14,%rax,8), %rcx  # A[i,j]
    movsd (%rcx), %xmm2

    movq  %r12, %rax
    imulq %r15, %rax
    addq  %r10, %rax
    leaq  (%r14,%rax,8), %rdx  # A[k,j]
    movsd (%rdx), %xmm3

    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm2
    movsd %xmm2, (%rcx)

    incq  %r10
    jmp   update_j
elim_next_i:
    incq  %rbx
    jmp   elim_loop

next_k:
    incq  %r12
    jmp   loop_k

pivot_zero:
    # return k+1 (1-based)
    leaq  1(%r12), %rax
    jmp   done

done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.Lsign_bit:
    .quad 0x8000000000000000
    .quad 0x0000000000000000
