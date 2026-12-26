.text
.globl jacobi2d

.section .rodata
.align 8
.Lzero_point_two:
    .quad 0x3FC999999999999A

.text

jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    leaq (%rdi, %rdi), %rdi

    vmovsd .Lzero_point_two(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    movq %rsi, %rax
    imulq $8, %rax, %rax
    movq %rax, %rbx

    movq %rsi, %r12
    leaq -2(%rsi), %r14

    .Lhalf_step_loop:
        cmpq $0, %rdi
        jle .Ldone

        leaq (%rdx, %rbx), %r10
        movq %rdx, %r11
        leaq (%rdx, %rbx, 2), %r15
        leaq (%rcx, %rbx), %r13

        movl $1, %r8d

        .Lrow_loop:
            cmpl %r14d, %r8d
            ja .Lrow_done

            movl $1, %r9d
            .Lvec_loop:
                leal -2(%rsi), %eax
                andl $-4, %eax
                leal 1(%eax), %eax
                cmpl %eax, %r9d
                jae .Lscalar_part

                imull $8, %r9d, %eax

                vmovupd (%r10, %rax), %ymm0
                vaddpd -8(%r10, %rax), %ymm0, %ymm0
                vaddpd 8(%r10, %rax), %ymm0, %ymm0
                vaddpd (%r11, %rax), %ymm0, %ymm0
                vaddpd (%r15, %rax), %ymm0, %ymm0
                vmulpd %ymm15, %ymm0, %ymm0
                vmovupd %ymm0, (%r13, %rax)

                addl $4, %r9d
                jmp .Lvec_loop

            .Lscalar_part:
                .Lscalar_loop:
                    leal -1(%rsi), %eax
                    cmpl %eax, %r9d
                    jae .Lrow_advance

                    imull $8, %r9d, %eax
                    movsd (%r10, %rax), %xmm0
                    addsd -8(%r10, %rax), %xmm0
                    addsd 8(%r10, %rax), %xmm0
                    addsd (%r11, %rax), %xmm0
                    addsd (%r15, %rax), %xmm0
                    mulsd %xmm15, %xmm0
                    movsd %xmm0, (%r13, %rax)

                    incl %r9d
                    jmp .Lscalar_loop

                .Lrow_advance:
                    addq %rbx, %r10
                    addq %rbx, %r11
                    addq %rbx, %r15
                    addq %rbx, %r13
                    incl %r8d
                    jmp .Lrow_loop

            .Lrow_done:
                xchgq %rdx, %rcx
                decl %rdi
                jmp .Lhalf_step_loop

    .Ldone:
        vzeroupper
        popq %r15
        popq %r14
        popq %r13
        popq %r12
        popq %rbx
        ret
