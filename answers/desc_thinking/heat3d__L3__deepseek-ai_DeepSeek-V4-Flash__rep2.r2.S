.text
.globl heat3d
.type heat3d, @function

heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp

    # Load constants
    movq $0x3fc0000000000000, %rax   # 0.125 as double
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15   # ymm15 = 0.125 everywhere
    movq $0x4018000000000000, %rax   # 6.0 as double
    vmovq %rax, %xmm14
    vbroadcastsd %xmm14, %ymm14   # ymm14 = 6.0 everywhere

    mov %rdi, %r14        # tsteps
    mov %rsi, %r15        # n
    mov %rdx, %r12        # A
    mov %rcx, %r13        # B

    xor %r11, %r11
tstep_loop:
    cmp %r14, %r11
    jge done

    # Phase AB: B = A + stencil
    mov $1, %rbx
i_loop_AB:
    cmp %r15, %rbx
    jge end_i_AB
    lea -1(%r15), %rax
    cmp %rbx, %rax
    jle end_i_AB

    mov $1, %rcx
j_loop_AB:
    cmp %r15, %rcx
    jge end_j_AB
    lea -1(%r15), %rax
    cmp %rcx, %rax
    jle end_j_AB

    mov %rbx, %rax
    imul %r15, %rax
    add %rcx, %rax
    imul %r15, %rax
    add $1, %rax
    mov %rax, %r8         # base index for k=1

    mov $1, %r10
k_loop_AB:
    cmp %r15, %r10
    jge end_k_AB
    lea -1(%r15), %rax
    cmp %r10, %rax
    jle end_k_AB

    # Vector path if 4 more elements
    lea 3(%r10), %rax
    cmp %r15, %rax
    jge scalar_k_AB

    # Compute indices for neighbors
    mov %r8, %r9
    sub $1, %r9
    mov %r8, %rax
    add $1, %rax

    # i-1
    lea -1(%rbx), %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovupd (%r12,%rdx,8), %ymm0
    # i+1
    lea 1(%rbx), %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovupd (%r12,%rdx,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    # j-1
    mov %rbx, %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    sub $1, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovupd (%r12,%rdx,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    # j+1
    mov %rbx, %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    add $1, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovupd (%r12,%rdx,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    # k-1
    vmovupd (%r12,%r9,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    # k+1
    vmovupd (%r12,%r8,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0

    # Load center A
    vmovupd (%r12,%r8,8), %ymm6
    vmulpd %ymm6, %ymm14, %ymm7   # 6*A
    vsubpd %ymm7, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vaddpd %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r8,8)

    add $4, %r10
    add $4, %r8
    jmp k_loop_AB

scalar_k_AB:
    mov %r8, %r9
    # single element
    mov %rbx, %rax
    imul %r15, %rax
    add %rcx, %rax
    imul %r15, %rax
    add %r10, %rax
    mov %rax, %r8

    # i-1
    lea -1(%rbx), %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovsd (%r12,%rdx,8), %xmm0
    # i+1
    lea 1(%rbx), %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovsd (%r12,%rdx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    # j-1
    mov %rbx, %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    sub $1, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovsd (%r12,%rdx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    # j+1
    mov %rbx, %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    add $1, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovsd (%r12,%rdx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    # k-1
    mov %r8, %rax
    sub $1, %rax
    vmovsd (%r12,%rax,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    # k+1
    mov %r8, %rax
    add $1, %rax
    vmovsd (%r12,%rax,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0

    vmovsd (%r12,%r8,8), %xmm1
    vmovsd %xmm1, %xmm2
    vmulpd %xmm14, %xmm2, %xmm2
    vsubpd %xmm2, %xmm0, %xmm0
    vmulpd %xmm15, %xmm0, %xmm0
    vaddpd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%r8,8)

    inc %r10
    inc %r8
    jmp k_loop_AB

end_k_AB:
    inc %rcx
    jmp j_loop_AB
end_j_AB:
    inc %rbx
    jmp i_loop_AB
end_i_AB:

    # Phase BA: A = B + stencil
    mov $1, %rbx
i_loop_BA:
    cmp %r15, %rbx
    jge end_i_BA
    lea -1(%r15), %rax
    cmp %rbx, %rax
    jle end_i_BA

    mov $1, %rcx
j_loop_BA:
    cmp %r15, %rcx
    jge end_j_BA
    lea -1(%r15), %rax
    cmp %rcx, %rax
    jle end_j_BA

    mov %rbx, %rax
    imul %r15, %rax
    add %rcx, %rax
    imul %r15, %rax
    add $1, %rax
    mov %rax, %r8

    mov $1, %r10
k_loop_BA:
    cmp %r15, %r10
    jge end_k_BA
    lea -1(%r15), %rax
    cmp %r10, %rax
    jle end_k_BA

    lea 3(%r10), %rax
    cmp %r15, %rax
    jge scalar_k_BA

    mov %r8, %r9
    sub $1, %r9
    mov %r8, %rax
    add $1, %rax

    # i-1
    lea -1(%rbx), %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovupd (%r13,%rdx,8), %ymm0
    # i+1
    lea 1(%rbx), %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovupd (%r13,%rdx,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    # j-1
    mov %rbx, %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    sub $1, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovupd (%r13,%rdx,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    # j+1
    mov %rbx, %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    add $1, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovupd (%r13,%rdx,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    # k-1
    vmovupd (%r13,%r9,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    # k+1
    vmovupd (%r13,%r8,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0

    vmovupd (%r13,%r8,8), %ymm6
    vmulpd %ymm6, %ymm14, %ymm7
    vsubpd %ymm7, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vaddpd %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r8,8)

    add $4, %r10
    add $4, %r8
    jmp k_loop_BA

scalar_k_BA:
    mov %rbx, %rax
    imul %r15, %rax
    add %rcx, %rax
    imul %r15, %rax
    add %r10, %rax
    mov %rax, %r8

    # i-1
    lea -1(%rbx), %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovsd (%r13,%rdx,8), %xmm0
    # i+1
    lea 1(%rbx), %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovsd (%r13,%rdx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    # j-1
    mov %rbx, %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    sub $1, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovsd (%r13,%rdx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    # j+1
    mov %rbx, %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    add $1, %rdx
    imul %r15, %rdx
    add %r10, %rdx
    vmovsd (%r13,%rdx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    # k-1
    mov %r8, %rax
    sub $1, %rax
    vmovsd (%r13,%rax,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    # k+1
    mov %r8, %rax
    add $1, %rax
    vmovsd (%r13,%rax,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0

    vmovsd (%r13,%r8,8), %xmm1
    vmovsd %xmm1, %xmm2
    vmulpd %xmm14, %xmm2, %xmm2
    vsubpd %xmm2, %xmm0, %xmm0
    vmulpd %xmm15, %xmm0, %xmm0
    vaddpd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%r8,8)

    inc %r10
    inc %r8
    jmp k_loop_BA

end_k_BA:
    inc %rcx
    jmp j_loop_BA
end_j_BA:
    inc %rbx
    jmp i_loop_BA
end_i_BA:

    inc %r11
    jmp tstep_loop

done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size heat3d, .-heat3d
