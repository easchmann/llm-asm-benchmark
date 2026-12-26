    .text
    .globl sort8
    .type sort8, @function
sort8:
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbp
    pushq %rbx

    movq %rdi, %r13      # r13 = n
    movq %rsi, %r12      # r12 = a

    # Loop over each block of 8
    movq $0, %rbx
.Louter:
    # v = a + rbx
    leaq (%r12, %rbx, 8), %rbp  # rbp = pointer to v[0]

    # Load the 8 longs
    # We'll store them in r10-r11, r15, and on stack for safety
    # Actually, let's just work with memory directly since we need to store back
    # But for speed, let's load into registers and store back at the end

    # Let me think about this differently.
    # The 19 comparisons form a sorting network. Let me trace through which
    # pairs are compared in what order and figure out if we can do this
    # purely in registers.

    # Let's load all 8 values into registers:
    # Use: r14, r11, r10, r9, r8, rsi, rdx, rcx
    # Wait, rsi and rdi are inputs. rdi=n (saved in r13), rsi=a (saved in r12)
    # So we can use: r14, r11, r10, r9, r8, rsi, rdx, rcx

    movq 0*8(%rbp), %r14   # v[0] -> r14
    movq 1*8(%rbp), %r11   # v[1] -> r11
    movq 2*8(%rbp), %r10   # v[2] -> r10
    movq 3*8(%rbp), %r9    # v[3] -> r9
    movq 4*8(%rbp), %r8    # v[4] -> r8
    movq 5*8(%rbp), %rsi   # v[5] -> rsi
    movq 6*8(%rbp), %rdx   # v[6] -> rdx
    movq 7*8(%rbp), %rcx   # v[7] -> rcx

    # Now perform the 19 compare-exchange operations
    # NET[0]: (0,1) -> r14, r11
    cmpq %r11, %r14
    jle .L0_done
    xchgq %r11, %r14
.L0_done:

    # NET[1]: (2,3) -> r10, r9
    cmpq %r9, %r10
    jle .L1_done
    xchgq %r9, %r10
.L1_done:

    # NET[2]: (4,5) -> r8, rsi
    cmpq %rsi, %r8
    jle .L2_done
    xchgq %rsi, %r8
.L2_done:

    # NET[3]: (6,7) -> rdx, rcx
    cmpq %rcx, %rdx
    jle .L3_done
    xchgq %rcx, %rdx
.L3_done:

    # NET[4]: (0,2) -> r14, r10
    cmpq %r10, %r14
    jle .L4_done
    xchgq %r10, %r14
.L4_done:

    # NET[5]: (1,3) -> r11, r9
    cmpq %r9, %r11
    jle .L5_done
    xchgq %r9, %r11
.L5_done:

    # NET[6]: (4,6) -> r8, rdx
    cmpq %rdx, %r8
    jle .L6_done
    xchgq %rdx, %r8
.L6_done:

    # NET[7]: (5,7) -> rsi, rcx
    cmpq %rcx, %rsi
    jle .L7_done
    xchgq %rcx, %rsi
.L7_done:

    # NET[8]: (1,2) -> r11, r10
    cmpq %r10, %r11
    jle .L8_done
    xchgq %r10, %r11
.L8_done:

    # NET[9]: (5,6) -> rsi, rdx
    cmpq %rdx, %rsi
    jle .L9_done
    xchgq %rdx, %rsi
.L9_done:

    # NET[10]: (0,4) -> r14, r8
    cmpq %r8, %r14
    jle .L10_done
    xchgq %r8, %r14
.L10_done:

    # NET[11]: (3,7) -> r9, rcx
    cmpq %rcx, %r9
    jle .L11_done
    xchgq %rcx, %r9
.L11_done:

    # NET[12]: (1,5) -> r11, rsi
    cmpq %rsi, %r11
    jle .L12_done
    xchgq %rsi, %r11
.L12_done:

    # NET[13]: (2,6) -> r10, rdx
    cmpq %rdx, %r10
    jle .L13_done
    xchgq %rdx, %r10
.L13_done:

    # NET[14]: (1,4) -> r11, r8
    cmpq %r8, %r11
    jle .L14_done
    xchgq %r8, %r11
.L14_done:

    # NET[15]: (3,6) -> r9, rdx
    cmpq %rdx, %r9
    jle .L15_done
    xchgq %rdx, %r9
.L15_done:

    # NET[16]: (2,4) -> r10, r8
    cmpq %r8, %r10
    jle .L16_done
    xchgq %r8, %r10
.L16_done:

    # NET[17]: (3,5) -> r9, rsi
    cmpq %rsi, %r9
    jle .L17_done
    xchgq %rsi, %r9
.L17_done:

    # NET[18]: (3,4) -> r9, r8
    cmpq %r8, %r9
    jle .L18_done
    xchgq %r8, %r9
.L18_done:

    # Store back
    movq %r14, 0*8(%rbp)   # v[0]
    movq %r11, 1*8(%rbp)   # v[1]
    movq %r10, 2*8(%rbp)   # v[2]
    movq %r9,  3*8(%rbp)   # v[3]
    movq %r8,  4*8(%rbp)   # v[4]
    movq %rsi, 5*8(%rbp)   # v[5]
    movq %rdx, 6*8(%rbp)   # v[6]
    movq %rcx, 7*8(%rbp)   # v[7]

    # Next block
    addq $8, %rbx
    cmpq %r13, %rbx
    jl .Louter

    popq %rbx
    popq %rbp
    popq %r12
    popq %r13
    popq %r14
    ret
