.globl atax
.text
atax:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov %rdi, %r12      # m
    mov %rsi, %r13      # n
    mov %rdx, %r14      # A
    mov %rcx, %r15      # x
    mov %r8,  %rbx      # y
    mov %r9,  %rbp      # tmp

    # ---- zero y[0..n-1] ----
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
.Lzero_y_loop:
    lea 4(%rax), %rcx
    cmp %r13, %rcx
    jg .Lzero_y_tail
    vmovupd %ymm0, (%rbx,%rax,8)
    mov %rcx, %rax
    jmp .Lzero_y_loop
.Lzero_y_tail:
    cmp %r13, %rax
    jge .Lzero_y_done
    movq $0, (%rbx,%rax,8)
    inc %rax
    jmp .Lzero_y_tail
.Lzero_y_done:

    xor %r10, %r10        # i = 0
.Li_loop:
    cmp %r12, %r10
    jge .Ldone

    mov %r10, %rax
    imul %r13, %rax
    lea (%r14,%rax,8), %rcx   # rcx = row pointer A + i*n

    # ---- tmp[i] = dot(A[i,:], x) ----
    vxorpd %ymm1, %ymm1, %ymm1
    xor %rdx, %rdx            # j = 0
.Ldot_loop:
    lea 4(%rdx), %rax
    cmp %r13, %rax
    jg .Ldot_tail
    vmovupd (%rcx,%rdx,8), %ymm2
    vmovupd (%r15,%rdx,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    mov %rax, %rdx
    jmp .Ldot_loop
.Ldot_tail:
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   # low64 of xmm1 = sum of 4 lanes
.Ldot_rem:
    cmp %r13, %rdx
    jge .Ldot_done
    vmovsd (%rcx,%rdx,8), %xmm2
    vmovsd (%r15,%rdx,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    inc %rdx
    jmp .Ldot_rem
.Ldot_done:
    vmovsd %xmm1, (%rbp,%r10,8)   # tmp[i] = sum

    # ---- y[j] += A[i,j] * tmp[i] ----
    vbroadcastsd %xmm1, %ymm5
    xor %rdx, %rdx
.Ly_loop:
    lea 4(%rdx), %rax
    cmp %r13, %rax
    jg .Ly_tail
    vmovupd (%rcx,%rdx,8), %ymm2
    vmovupd (%rbx,%rdx,8), %ymm3
    vmulpd %ymm5, %ymm2, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rdx,8)
    mov %rax, %rdx
    jmp .Ly_loop
.Ly_tail:
    cmp %r13, %rdx
    jge .Ly_done
    vmovsd (%rcx,%rdx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%rbx,%rdx,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx,%rdx,8)
    inc %rdx
    jmp .Ly_tail
.Ly_done:
    inc %r10
    jmp .Li_loop

.Ldone:
    vzeroupper
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
