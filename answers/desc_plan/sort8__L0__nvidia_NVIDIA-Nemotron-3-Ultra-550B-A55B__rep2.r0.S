.section .text
.globl sort8
.type sort8, @function
sort8:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp

    # Arguments: n in %rdi, a in %rsi
    # Loop counter in %rcx, initialized from n
    movq    %rdi, %rcx

.Lloop:
    # Exit if counter reached zero (handles n=0 case, though n>0 guaranteed)
    testq   %rcx, %rcx
    jz      .Lend

    # Load 8 elements from current group (%rsi) into registers
    # v[0]=%rax, v[1]=%rdi, v[2]=%rdx, v[3]=%r8
    # v[4]=%r9, v[5]=%r10, v[6]=%r11, v[7]=%rbx
    movq    (%rsi), %rax
    movq    8(%rsi), %rdi
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r8
    movq    32(%rsi), %r9
    movq    40(%rsi), %r10
    movq    48(%rsi), %r11
    movq    56(%rsi), %rbx

    # Sorting network: 19 compare-swap steps
    # Swap macro using %rbp as temporary:
    #   movq src_lo, %rbp
    #   cmpq src_hi, src_lo
    #   cmovg src_hi, src_lo
    #   cmovg %rbp, src_hi

    # Step 0: {0, 1} -> %rax, %rdi
    movq    %rax, %rbp
    cmpq    %rdi, %rax
    cmovg   %rdi, %rax
    cmovg   %rbp, %rdi

    # Step 1: {2, 3} -> %rdx, %r8
    movq    %rdx, %rbp
    cmpq    %r8, %rdx
    cmovg   %r8, %rdx
    cmovg   %rbp, %r8

    # Step 2: {4, 5} -> %r9, %r10
    movq    %r9, %rbp
    cmpq    %r10, %r9
    cmovg   %r10, %r9
    cmovg   %rbp, %r10

    # Step 3: {6, 7} -> %r11, %rbx
    movq    %r11, %rbp
    cmpq    %rbx, %r11
    cmovg   %rbx, %r11
    cmovg   %rbp, %rbx

    # Step 4: {0, 2} -> %rax, %rdx
    movq    %rax, %rbp
    cmpq    %rdx, %rax
    cmovg   %rdx, %rax
    cmovg   %rbp, %rdx

    # Step 5: {1, 3} -> %rdi, %r8
    movq    %rdi, %rbp
    cmpq    %r8, %rdi
    cmovg   %r8, %rdi
    cmovg   %rbp, %r8

    # Step 6: {4, 6} -> %r9, %r11
    movq    %r9, %rbp
    cmpq    %r11, %r9
    cmovg   %r11, %r9
    cmovg   %rbp, %r11

    # Step 7: {5, 7} -> %r10, %rbx
    movq    %r10, %rbp
    cmpq    %rbx, %r10
    cmovg   %rbx, %r10
    cmovg   %rbp, %rbx

    # Step 8: {1, 2} -> %rdi, %rdx
    movq    %rdi, %rbp
    cmpq    %rdx, %rdi
    cmovg   %rdx, %rdi
    cmovg   %rbp, %rdx

    # Step 9: {5, 6} -> %r10, %r11
    movq    %r10, %rbp
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %rbp, %r11

    # Step 10: {0, 4} -> %rax, %r9
    movq    %rax, %rbp
    cmpq    %r9, %rax
    cmovg   %r9, %rax
    cmovg   %rbp, %r9

    # Step 11: {3, 7} -> %r8, %rbx
    movq    %r8, %rbp
    cmpq    %rbx, %r8
    cmovg   %rbx, %r8
    cmovg   %rbp, %rbx

    # Step 12: {1, 5} -> %rdi, %r10
    movq    %rdi, %rbp
    cmpq    %r10, %rdi
    cmovg   %r10, %rdi
    cmovg   %rbp, %r10

    # Step 13: {2, 6} -> %rdx, %r11
    movq    %rdx, %rbp
    cmpq    %r11, %rdx
    cmovg   %r11, %rdx
    cmovg   %rbp, %r11

    # Step 14: {1, 4} -> %rdi, %r9
    movq    %rdi, %rbp
    cmpq    %r9, %rdi
    cmovg   %r9, %rdi
    cmovg   %rbp, %r9

    # Step 15: {3, 6} -> %r8, %r11
    movq    %r8, %rbp
    cmpq    %r11, %r8
    cmovg   %r11, %r8
    cmovg   %rbp, %r11

    # Step 16: {2, 4} -> %rdx, %r9
    movq    %rdx, %rbp
    cmpq    %r9, %rdx
    cmovg   %r9, %rdx
    cmovg   %rbp, %r9

    # Step 17: {3, 5} -> %r8, %r10
    movq    %r8, %rbp
    cmpq    %r10, %r8
    cmovg   %r10, %r8
    cmovg   %rbp, %r10

    # Step 18: {3, 4} -> %r8, %r9
    movq    %r8, %rbp
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %rbp, %r9

    # Store sorted 8 elements back to memory
    movq    %rax, (%rsi)
    movq    %rdi, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8, 24(%rsi)
    movq    %r9, 32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    # Advance to next group (8 * 8 = 64 bytes)
    addq    $64, %rsi
    # Decrement counter by 8 elements
    subq    $8, %rcx
    jnz     .Lloop

.Lend:
    # Epilogue: restore callee-saved registers
    popq    %rbp
    popq    %rbx
    ret

.size sort8, .-sort8
