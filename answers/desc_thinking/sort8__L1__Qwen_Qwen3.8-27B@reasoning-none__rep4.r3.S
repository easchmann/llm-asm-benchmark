    .text
    .globl sort8
    .type sort8, @function

sort8:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # %rdi = n, %rsi = a
    # Number of groups = n / 8
    movq %rdi, %rcx
    sarq $3, %rcx          # rcx = number of groups
    movq %rsi, %r8         # r8 = base pointer to array

    .Louter:
    testq %rcx, %rcx
    je .Lend_outer

    decq %rcx

    # Process one group of 8 elements starting at r8
    # Load 8 elements
    movq 0(%r8), %rax      # e0
    movq 8(%r8), %rbx      # e1
    movq 16(%r8), %r12     # e2
    movq 24(%r8), %r13     # e3
    movq 32(%r8), %r14     # e4
    movq 40(%r8), %r15     # e5
    movq 48(%r8), %rcx     # e6
    movq 56(%r8), %rdx     # e7

    # Sort these 8 values using comparison-exchange network
    # We'll use a known sorting network for 8 elements.
    # The network has the following comparison-exchange steps:
    # 
    # Using registers: rax=e0, rbx=e1, r12=e2, r13=e3, r14=e4, r15=e5, rcx=e6, rdx=e7
    #
    # Step 1: compare (0,1), (2,3), (4,5), (6,7)
    # Step 2: compare (0,2), (1,3), (4,6), (5,7)
    # Step 3: compare (0,4), (1,5), (2,6), (3,7)
    # Step 4: compare (1,4), (2,5)
    # Step 5: compare (2,4)

    # Step 1: compare (e0,e1), (e2,e3), (e4,e5), (e6,e7)
    cmpq %rbx, %rax
    jbe .Ls1a_done
    xchgq %rax, %rbx
.Ls1a_done:

    cmpq %r13, %r12
    jbe .Ls1b_done
    xchgq %r12, %r13
.Ls1b_done:

    cmpq %r15, %r14
    jbe .Ls1c_done
    xchgq %r14, %r15
.Ls1c_done:

    cmpq %rdx, %rcx
    jbe .Ls1d_done
    xchgq %rcx, %rdx
.Ls1d_done:

    # Step 2: compare (e0,e2), (e1,e3), (e4,e6), (e5,e7)
    cmpq %r12, %rax
    jbe .Ls2a_done
    xchgq %rax, %r12
.Ls2a_done:

    cmpq %r13, %rbx
    jbe .Ls2b_done
    xchgq %rbx, %r13
.Ls2b_done:

    cmpq %rcx, %r14
    jbe .Ls2c_done
    xchgq %r14, %rcx
.Ls2c_done:

    cmpq %rdx, %r15
    jbe .Ls2d_done
    xchgq %r15, %rdx
.Ls2d_done:

    # Step 3: compare (e0,e4), (e1,e5), (e2,e6), (e3,e7)
    cmpq %r14, %rax
    jbe .Ls3a_done
    xchgq %rax, %r14
.Ls3a_done:

    cmpq %r15, %rbx
    jbe .Ls3b_done
    xchgq %rbx, %r15
.Ls3b_done:

    cmpq %rcx, %r12
    jbe .Ls3c_done
    xchgq %r12, %rcx
.Ls3c_done:

    cmpq %rdx, %r13
    jbe .Ls3d_done
    xchgq %r13, %rdx
.Ls3d_done:

    # Step 4: compare (e1,e4), (e2,e5)
    cmpq %r14, %rbx
    jbe .Ls4a_done
    xchgq %rbx, %r14
.Ls4a_done:

    cmpq %r15, %r12
    jbe .Ls4b_done
    xchgq %r12, %r15
.Ls4b_done:

    # Step 5: compare (e2,e4)
    cmpq %r14, %r12
    jbe .Ls5a_done
    xchgq %r12, %r14
.Ls5a_done:

    # Store back
    movq %rax, 0(%r8)
    movq %rbx, 8(%r8)
    movq %r12, 16(%r8)
    movq %r13, 24(%r8)
    movq %r14, 32(%r8)
    movq %r15, 40(%r8)
    movq %rcx, 48(%r8)
    movq %rdx, 56(%r8)

    addq $64, %r8          # advance to next group
    jmp .Louter

.Lend_outer:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size sort8, .-sort8
