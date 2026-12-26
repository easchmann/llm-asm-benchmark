.globl trmm
.text
.type trmm,@function

trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r8          # r8 = m
    movq %rsi, %r9          # r9 = n
    movq %rdx, %r10         # r10 = A
    movq %rcx, %r11         # r11 = B

    vmovddup %xmm0, %xmm1          # xmm1 = [alpha, alpha]
    vinsertf128 $1, %xmm1, %ymm1, %ymm1   # ymm1 = [alpha x4]

    movq %r9, %r12
    shlq $3, %r12           # r12 = n*8

    movq %r8, %r13
    shlq $3, %r13           # r13 = m*8

    xorq %rbx, %rbx          # i

row_loop:
    cmpq %r8, %rbx
    jge done

    movq %rbx, %rax
    imulq %r12, %rax
    leaq (%r11, %rax), %r14   # r14 = &B[i][0]

    leaq 1(%rbx), %r15        # k = i+1

k_loop:
    cmpq %r8, %r15
    jge k_loop_done

    movq %r15, %rax
    imulq %r13, %rax
    movq %rbx, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    addq %r10, %rax
    vmovsd (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    movq %r15, %rax
    imulq %r12, %rax
    leaq (%r11, %rax), %rcx

    xorq %rdx, %rdx
col_loop4:
    movq %r9, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl col_loop1

    movq %rdx, %rax
    shlq $3, %rax
    vmovupd (%r14, %rax), %ymm3
    vmovupd (%rcx, %rax), %ymm4
    vfmadd231pd %ymm2, %ymm4, %ymm3
    vmovupd %ymm3, (%r14, %rax)

    addq $4, %rdx
    jmp col_loop4

col_loop1:
    cmpq %r9, %rdx
    jge col_loop_done

    movq %rdx, %rax
    shlq $3, %rax
    vmovsd (%r14, %rax), %xmm3
    vmovsd (%rcx, %rax), %xmm4
    vfmadd231sd %xmm2, %xmm4, %xmm3
    vmovsd %xmm3, (%r14, %rax)

    incq %rdx
    jmp col_loop1

col_loop_done:
    incq %r15
    jmp k_loop

k_loop_done:
    xorq %rdx, %rdx
scale_loop4:
    movq %r9, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl scale_loop1

    movq %rdx, %rax
    shlq $3, %rax
    vmovupd (%r14, %rax), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r14, %rax)

    addq $4, %rdx
    jmp scale_loop4

scale_loop1:
    cmpq %r9, %rdx
    jge scale_loop_done

    movq %rdx, %rax
    shlq $3, %rax
    vmovsd (%r14, %rax), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%r14, %rax)

    incq %rdx
    jmp scale_loop1

scale_loop_done:
    incq %rbx
    jmp row_loop

done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size trmm, .-trmm
