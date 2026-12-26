.section .text
.globl bicg
.type bicg, @function
bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          # m
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # s
    mov     %r8,  %rbx          # q
    mov     %r9,  %rbp          # p
    mov     56(%rsp), %r10      # r (7th argument)

    # Zero s (output)
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r11, %r11
    mov     %r12, %rcx
    shr     $2, %rcx
    test    %rcx, %rcx
    jz      1f
0:  vmovupd %ymm0, (%r15,%r11,8)
    add     $4, %r11
    dec     %rcx
    jnz     0b
1:  mov     %r12, %rcx
    and     $3, %rcx
    test    %rcx, %rcx
    jz      2f
    vxorpd  %xmm0, %xmm0, %xmm0
0:  vmovsd  %xmm0, (%r15,%r11,8)
    inc     %r11
    dec     %rcx
    jnz     0b
2:

    # s = A^T * r
    mov     %r10, %rsi          # r pointer
    mov     %r15, %rdi          # s pointer
    mov     %r14, %rdx          # current row of A
    xor     %r11, %r11          # i = 0
    mov     %r12, %r8
    shl     $3, %r8             # row_stride = m*8

3:  vmovsd  (%rsi,%r11,8), %xmm1
    vpbroadcastsd %xmm1, %ymm1

    mov     %r12, %r9
    shr     $2, %r9
    test    %r9, %r9
    jz      4f
    xor     %r10, %r10          # j = 0
3:  vmovupd (%rdx,%r10,8), %ymm2
    vmovupd (%rdi,%r10,8), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rdi,%r10,8)
    add     $4, %r10
    dec     %r9
    jnz     3b

4:  mov     %r12, %r9
    and     $3, %r9
    test    %r9, %r9
    jz      5f
    mov     %r12, %r10
    sub     %r9, %r10           # j = m - rem
4:  vmovsd  (%rdx,%r10,8), %xmm2
    vmovsd  (%rdi,%r10,8), %xmm3
    vfmadd231sd %xmm1, %xmm2, %xmm3
    vmovsd  %xmm3, (%rdi,%r10,8)
    inc     %r10
    dec     %r9
    jnz     4b

5:  inc     %r11
    add     %r8, %rdx           # next row
    cmp     %r13, %r11
    jl      3b

    # Zero q (output)
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r11, %r11
    mov     %r13, %rcx
    shr     $2, %rcx
    test    %rcx, %rcx
    jz      1f
0:  vmovupd %ymm0, (%rbx,%r11,8)
    add     $4, %r11
    dec     %rcx
    jnz     0b
1:  mov     %r13, %rcx
    and     $3, %rcx
    test    %rcx, %rcx
    jz      2f
    vxorpd  %xmm0, %xmm0, %xmm0
0:  vmovsd  %xmm0, (%rbx,%r11,8)
    inc     %r11
    dec     %rcx
    jnz     0b
2:

    # q = A * p
    mov     %rbx, %rsi          # q pointer
    mov     %rbp, %rdi          # p pointer
    mov     %r14, %rdx          # A base
    xor     %r11, %r11          # i = 0
    # %r8 still holds row_stride

3:  vxorpd  %ymm4, %ymm4, %ymm4

    mov     %r12, %r9
    shr     $2, %r9
    test    %r9, %r9
    jz      4f
    xor     %r10, %r10          # j = 0
3:  vmovupd (%rdx,%r10,8), %ymm2
    vmovupd (%rdi,%r10,8), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm4
    add     $4, %r10
    dec     %r9
    jnz     3b

4:  vxorpd  %xmm5, %xmm5, %xmm5
    mov     %r12, %r9
    and     $3, %r9
    test    %r9, %r9
    jz      5f
    mov     %r12, %r10
    sub     %r9, %r10           # j = m - rem
4:  vmovsd  (%rdx,%r10,8), %xmm2
    vmovsd  (%rdi,%r10,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5
    inc     %r10
    dec     %r9
    jnz     4b

5:  vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%r11,8)

    inc     %r11
    add     %r8, %rdx
    cmp     %r13, %r11
    jl      3b

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size bicg, .-bicg
