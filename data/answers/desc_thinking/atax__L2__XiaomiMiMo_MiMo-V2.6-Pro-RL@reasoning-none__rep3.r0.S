    .text
    .globl atax
    .type atax, @function

atax:
    pushq %rbx
    pushq %rbp

    xorl %r10d, %r10d
.L_loop_i1:
    cmpl %edi, %r10d
    jge .L_loop_i1_done

    movl %r10d, %eax
    imulq %rsi, %rax
    leaq (%rdx, %rax, 8), %rbx

    vxorpd %ymm0, %ymm0, %ymm0
    xorl %r11d, %r11d

.L_loop_j1_vec:
    movl %esi, %eax
    subl $3, %eax
    cmpl %r11d, %eax
    jl .L_loop_j1_vec_done

    vmovupd (%rbx, %r11, 8), %ymm1
    vmovupd (%rcx, %r11, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addl $4, %r11d
    jmp .L_loop_j1_vec
.L_loop_j1_vec_done:

    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm3

.L_loop_j1_scalar:
    cmpl %esi, %r11d
    jge .L_loop_j1_scalar_done

    vmovsd (%rbx, %r11, 8), %xmm1
    vmulsd (%rcx, %r11, 8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3

    incl %r11d
    jmp .L_loop_j1_scalar
.L_loop_j1_scalar_done:

    vmovsd %xmm3, (%r9, %r10, 8)

    incl %r10d
    jmp .L_loop_i1
.L_loop_i1_done:

    vxorpd %ymm0, %ymm0, %ymm0
    xorl %r10d, %r10d
.L_zero_y_vec:
    movl %esi, %eax
    subl $3, %eax
    cmpl %r10d, %eax
    jl .L_zero_y_vec_done

    vmovupd %ymm0, (%r8, %r10, 8)
    addl $4, %r10d
    jmp .L_zero_y_vec
.L_zero_y_vec_done:

.L_zero_y_scalar:
    cmpl %esi, %r10d
    jge .L_zero_y_scalar_done
    vmovq %xmm0, (%r8, %r10, 8)
    incl %r10d
    jmp .L_zero_y_scalar
.L_zero_y_scalar_done:

    xorl %r10d, %r10d
.L_loop_i2:
    cmpl %edi, %r10d
    jge .L_loop_i2_done

    movl %r10d, %eax
    imulq %rsi, %rax
    leaq (%rdx, %rax, 8), %rbx

    vmovsd (%r9, %r10, 8), %xmm1

    xorl %r11d, %r11d
.L_loop_j2_vec:
    movl %esi, %eax
    subl $3, %eax
    cmpl %r11d, %eax
    jl .L_loop_j2_vec_done

    vmovupd (%r8, %r11, 8), %ymm2
    vmovupd (%rbx, %r11, 8), %ymm3
    vbroadcastsd %xmm1, %ymm4
    
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r8, %r11, 8)

    addl $4, %r11d
    jmp .L_loop_j2_vec
.L_loop_j2_vec_done:

.L_loop_j2_scalar:
    cmpl %esi, %r11d
    jge .L_loop_j2_scalar_done

    vmovsd (%r8, %r11, 8), %xmm2
    vmovsd (%rbx, %r11, 8), %xmm3
    vmulsd %xmm3, %xmm1, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r8, %r11, 8)

    incl %r11d
    jmp .L_loop_j2_scalar
.L_loop_j2_scalar_done:

    incl %r10d
    jmp .L_loop_i2
.L_loop_i2_done:

    popq %rbp
    popq %rbx

    vzeroupper
    ret
    .size atax, .-atax
