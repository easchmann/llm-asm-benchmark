/* heat3d: run tsteps steps of an explicit 3-D heat stencil */
    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          # tsteps
    movq %rsi, %r12          # n

    # r13 = n^2
    movq %r12, %rax
    imulq %r12, %rax
    movq %rax, %r13

    # r11 = n - 2, the highest interior index
    leaq -2(%r12), %r11

    # Macro for one full update pass:
    #   source = rdx, destination = rcx
    .macro UPDATE_PASS
        movq $1, %rbx        # i = 1
        .Li_loop\@:
            cmpq %r11, %rbx
            jg .Lend_i\@

            movq $1, %r8     # j = 1
            .Lj_loop\@:
                cmpq %r11, %r8
                jg .Lend_j\@

                movq $1, %r9 # k = 1
                .Lk_loop\@:
                    cmpq %r11, %r9
                    jg .Lend_k\@

                    # rax = i*n^2 + j*n + k
                    movq %rbx, %rax
                    imulq %r13, %rax
                    movq %r8, %r10
                    imulq %r12, %r10
                    addq %r10, %rax
                    addq %r9, %rax

                    # Load center; xmm1 initially = 2*center
                    movsd (%rdx,%rax,8), %xmm0
                    movsd %xmm0, %xmm1
                    addsd %xmm0, %xmm1

                    # up: (i+1,j,k) = index + n^2
                    movq %rax, %r10
                    addq %r13, %r10
                    movsd (%rdx,%r10,8), %xmm2
                    addsd %xmm2, %xmm1

                    # down: (i-1,j,k) = index - n^2
                    movq %rax, %r10
                    subq %r13, %r10
                    movsd (%rdx,%r10,8), %xmm2
                    addsd %xmm2, %xmm1

                    # right: (i,j+1,k) = index + n
                    movq %rax, %r10
                    addq %r12, %r10
                    movsd (%rdx,%r10,8), %xmm2
                    addsd %xmm2, %xmm1

                    # left: (i,j-1,k) = index - n
                    movq %rax, %r10
                    subq %r12, %r10
                    movsd (%rdx,%r10,8), %xmm2
                    addsd %xmm2, %xmm1

                    # front: (i,j,k+1) = index + 1
                    leaq 1(%rax), %r10
                    movsd (%rdx,%r10,8), %xmm2
                    addsd %xmm2, %xmm1

                    # back: (i,j,k-1) = index - 1
                    leaq -1(%rax), %r10
                    movsd (%rdx,%r10,8), %xmm2
                    addsd %xmm2, %xmm1

                    # Multiply by 0.125
                    mulsd .Lscale(%rip), %xmm1

                    # Store to destination
                    movsd %xmm1, (%rcx,%rax,8)

                    incq %r9
                    jmp .Lk_loop\@
                .Lend_k\@:

                incq %r8
                jmp .Lj_loop\@
            .Lend_j\@:

            incq %rbx
            jmp .Li_loop\@
        .Lend_i\@:
    .endm

step_loop:
    testq %rbp, %rbp
    jz done

    # pass 1: B = f(A), source = rdx(A), dest = rcx(B)
    UPDATE_PASS

    # swap source/destination: source = B, dest = A
    xchgq %rdx, %rcx

    # pass 2: A = f(B)
    UPDATE_PASS

    # swap back for the next step
    xchgq %rdx, %rcx

    decq %rbp
    jmp step_loop

done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lscale:
    .double 0.125
    .section .note.GNU-stack,"",@progbits
