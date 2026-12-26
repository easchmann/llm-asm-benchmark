.globl popcount
popcount:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n
    # rsi = a
    # rdx = counts

    # Compute r14 = a + n*8 (end pointer for full array)
    movq    %rdi, %r10
    shlq    $3, %r10            # n * 8
    leaq    (%rsi, %r10), %r14

    # Compute vector_end = a + (n - (n%4))*8
    movq    %rdi, %r11
    andq    $3, %r11            # n % 4
    subq    %r11, %rdi          # n - (n%4)
    shlq    $3, %rdi            # (n - n%4)*8
    leaq    (%rsi, %rdi), %r15  # vector_end

    # Setup pointers
    movq    %rsi, %r12          # a pointer
    movq    %rdx, %r13          # counts pointer

    # Vector loop (process 4 elements at a time)
    cmpq    %r15, %r12
    jae     .Ltail

.Lvector_loop:
    # Load 4 elements (32 bytes) from a
    vmovdqu (%r12), %ymm0

    # Extract each 64-bit element and popcnt
    # Lane 0 (low qword of low half)
    vmovq   %xmm0, %rax
    popcnt  %rax, %rax
    movq    %rax, (%r13)

    # Lane 1 (high qword of low half)
    vpextrq $1, %xmm0, %rax
    popcnt  %rax, %rax
    movq    %rax, 8(%r13)

    # Lane 2 (low qword of high half)
    vextracti128 $1, %ymm0, %xmm0
    vmovq   %xmm0, %rax
    popcnt  %rax, %rax
    movq    %rax, 16(%r13)

    # Lane 3 (high qword of high half)
    vpextrq $1, %xmm0, %rax
    popcnt  %rax, %rax
    movq    %rax, 24(%r13)

    # Advance pointers
    addq    $32, %r12
    addq    $32, %r13

    cmpq    %r15, %r12
    jb      .Lvector_loop

.Ltail:
    # Scalar tail loop (remaining 0..3 elements)
    cmpq    %r14, %r12
    jae     .Ldone

.Ltail_loop:
    movq    (%r12), %rax
    popcnt  %rax, %rax
    movq    %rax, (%r13)
    addq    $8, %r12
    addq    $8, %r13
    cmpq    %r14, %r12
    jb      .Ltail_loop

.Ldone:
    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
