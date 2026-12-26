    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %r12       # tsteps
    movq    %rsi, %r13       # n
    movq    %rdx, %r14       # A pointer
    movq    %rcx, %r15       # B pointer

    # Stride_i = n^2 (in elements)
    movq    %r13, %rax
    imulq   %rax, %rax
    movq    %rax, %rbx       # rbx = n^2

    # Interior bound = n-2
    movq    %r13, %r8
    subq    $2, %r8

    xorq    %r9, %r9         # step counter

step_loop:
    cmpq    %r12, %r9
    jge     done

    # Pass 1: A -> B
    movq    $1, %r10         # i
i_loop:
    cmpq    %r8, %r10
    jg      i_done
    movq    $1, %r11         # j
j_loop:
    cmpq    %r8, %r11
    jg      i_next

    # Compute base offset = (i*n + j)*n
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    imulq   %r13, %rax
    movq    %rax, %rcx       # rcx = base offset for i,j

    # k loop from 1 to n-2
    movq    $1, %rdx         # k
k_loop:
    cmpq    %r8, %rdx
    jg      j_next

    # Compute offset = base + k
    movq    %rcx, %rax
    addq    %rdx, %rax

    # A_ptr = A + offset*8
    leaq    (%r14,%rax,8), %rsi
    # B_ptr = B + offset*8
    leaq    (%r15,%rax,8), %rdi

    # Compute second difference in k direction
    movsd   -8(%rsi), %xmm0      # A[k-1]
    movsd   8(%rsi), %xmm1       # A[k+1]
    addsd   %xmm1, %xmm0
    movsd   (%rsi), %xmm2        # A[k]
    addsd   %xmm2, %xmm2
    subsd   %xmm2, %xmm0         # diff_k = A[k-1]+A[k+1]-2*A[k]

    # j direction: A[offset - n] and A[offset + n]
    movq    %r13, %rax
    negq    %rax
    movsd   (%rsi,%rax,8), %xmm1 # A[offset-n]
    movq    %r13, %rax
    movsd   (%rsi,%rax,8), %xmm3 # A[offset+n]
    addsd   %xmm3, %xmm1
    subsd   %xmm2, %xmm1         # diff_j = A[offset-n]+A[offset+n]-2*A[k]
    addsd   %xmm1, %xmm0         # total diff += diff_j

    # i direction: A[offset - n^2] and A[offset + n^2]
    movq    %rbx, %rax
    movsd   (%rsi,%rax,8), %xmm1   # A[offset + n^2]
    movq    %rbx, %rax
    negq    %rax
    movsd   (%rsi,%rax,8), %xmm3   # A[offset - n^2]
    addsd   %xmm3, %xmm1
    subsd   %xmm2, %xmm1           # diff_i = A[offset-n^2]+A[offset+n^2]-2*A[k]
    addsd   %xmm1, %xmm0           # total diff

    # B = A + 0.125 * total_diff
    movsd   (%rsi), %xmm3          # A
    movsd   .Lhalf(%rip), %xmm4
    mulsd   %xmm4, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%rdi)

    incq    %rdx
    jmp     k_loop

j_next:
    incq    %r11
    jmp     j_loop
i_next:
    incq    %r10
    jmp     i_loop
i_done:

    # Pass 2: B -> A (swap roles)
    # We need to update A from B. So we compute FROM B and write TO A.
    # Use r14 as source, r15 as dest temporarily.
    movq    %r14, %rsi       # src = A (but we want B as source)
    movq    %r15, %r14       # r14 = B (source)
    movq    %rsi, %r15       # r15 = A (dest)

    # Now r14 = source, r15 = dest for this pass
    movq    $1, %r10         # i
i_loop2:
    cmpq    %r8, %r10
    jg      i_done2
    movq    $1, %r11         # j
j_loop2:
    cmpq    %r8, %r11
    jg      i_next2

    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    imulq   %r13, %rax
    movq    %rax, %rcx       # base offset

    movq    $1, %rdx         # k
k_loop2:
    cmpq    %r8, %rdx
    jg      j_next2

    movq    %rcx, %rax
    addq    %rdx, %rax

    leaq    (%r14,%rax,8), %rsi   # source pointer (B)
    leaq    (%r15,%rax,8), %rdi   # dest pointer (A)

    # Second diff in k
    movsd   -8(%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%rsi), %xmm2
    addsd   %xmm2, %xmm2
    subsd   %xmm2, %xmm0

    # j direction
    movq    %r13, %rax
    negq    %rax
    movsd   (%rsi,%rax,8), %xmm1
    movq    %r13, %rax
    movsd   (%rsi,%rax,8), %xmm3
    addsd   %xmm3, %xmm1
    subsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # i direction
    movq    %rbx, %rax
    movsd   (%rsi,%rax,8), %xmm1
    movq    %rbx, %rax
    negq    %rax
    movsd   (%rsi,%rax,8), %xmm3
    addsd   %xmm3, %xmm1
    subsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # A = B + 0.125 * diff
    movsd   (%rsi), %xmm3
    movsd   .Lhalf(%rip), %xmm4
    mulsd   %xmm4, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%rdi)

    incq    %rdx
    jmp     k_loop2

j_next2:
    incq    %r11
    jmp     j_loop2
i_next2:
    incq    %r10
    jmp     i_loop2
i_done2:

    # Restore original pointers for next iteration (A and B swapped again)
    movq    %r14, %rsi
    movq    %r15, %r14
    movq    %rsi, %r15

    incq    %r9
    jmp     step_loop

done:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
.Lhalf:
    .double 0.125
