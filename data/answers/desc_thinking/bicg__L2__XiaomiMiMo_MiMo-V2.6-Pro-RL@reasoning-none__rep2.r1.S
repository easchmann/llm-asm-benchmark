    .text
    .globl bicg
    .type  bicg, @function
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %r11              // r11 = m
    movq    %rsi, %r10              // r10 = n
    movq    %rdx, %r12              // r12 = A
    movq    %rcx, %r13              // r13 = s
    movq    %r8, %r14               // r14 = q
    movq    %r9, %rbx               // rbx = p
    movq    16(%rbp), %r15          // r15 = r

    // Zero out s[0..m-1] exactly
    movq    %r13, %rdi
    movq    %r11, %rsi
    vpxor   %ymm0, %ymm0, %ymm0
zero_s:
    cmpq    $4, %rsi
    jb      zero_s_tail
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rsi
    jmp     zero_s
zero_s_tail:
    testq   %rsi, %rsi
    jz      zero_s_done
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rsi
    jmp     zero_s_tail
zero_s_done:

    movq    %r10, %r9               // r9 = row counter
    testq   %r9, %r9
    jz      done

row_loop:
    // ---- q[i] = dot(row i of A, p) ----
    vpxor   %ymm10, %ymm10, %ymm10
    vpxor   %ymm11, %ymm11, %ymm11
    vpxor   %ymm12, %ymm12, %ymm12
    vpxor   %ymm13, %ymm13, %ymm13
    vpxor   %xmm14, %xmm14, %xmm14

    movq    %r12, %rdi
    movq    %rbx, %rsi
    movq    %r11, %r8

dot_vec16:
    cmpq    $16, %r8
    jb      dot_vec4
    vmovupd (%rdi), %ymm0
    vmovupd 32(%rdi), %ymm1
    vmovupd 64(%rdi), %ymm2
    vmovupd 96(%rdi), %ymm3
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7
    vmulpd  %ymm0, %ymm4, %ymm0
    vmulpd  %ymm1, %ymm5, %ymm1
    vmulpd  %ymm2, %ymm6, %ymm2
    vmulpd  %ymm3, %ymm7, %ymm3
    vaddpd  %ymm0, %ymm10, %ymm10
    vaddpd  %ymm1, %ymm11, %ymm11
    vaddpd  %ymm2, %ymm12, %ymm12
    vaddpd  %ymm3, %ymm13, %ymm13
    addq    $128, %rdi
    addq    $128, %rsi
    subq    $16, %r8
    jmp     dot_vec16

dot_vec4:
    cmpq    $4, %r8
    jb      dot_vec1
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm10, %ymm10
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %r8
    jmp     dot_vec4

dot_vec1:
    testq   %r8, %r8
    jz      dot_reduce
    vmovsd  (%rdi), %xmm0
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm14, %xmm14
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %r8
    jmp     dot_vec1

dot_reduce:
    vaddpd  %ymm13, %ymm10, %ymm10
    vaddpd  %ymm12, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm10, %ymm10
    vextractf128 $1, %ymm10, %xmm11
    vaddpd  %xmm11, %xmm10, %xmm10
    vunpckhpd %xmm10, %xmm10, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm14, %xmm14

    vmovsd  %xmm14, (%r14)
    addq    $8, %r14

    // ---- s[j] += A[i][j] * r[i] ----
    vmovsd  (%r15), %xmm5
    vbroadcastsd %xmm5, %ymm5

    movq    %r12, %rdi
    movq    %r13, %rsi
    movq    %r11, %r8

acc_s:
    cmpq    $4, %r8
    jb      acc_s_tail
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm5, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %r8
    jmp     acc_s

acc_s_tail:
    testq   %r8, %r8
    jz      next_row
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm0, %xmm5, %xmm0
    vaddsd  (%rsi), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %r8
    jmp     acc_s_tail

next_row:
    leaq    (%r12, %r11, 8), %r12
    addq    $8, %r15
    decq    %r9
    jnz     row_loop

done:
    vzeroupper
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size bicg, .-bicg
