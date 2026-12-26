    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    # rdi = n, rsi = alpha, rdx = beta
    # rcx = A, r8 = B, r9 = tmp
    # stack after return address: x at rsp+8, y at rsp+16

    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12             # r12 = n
    movsd   %xmm0, %xmm14          # alpha
    movsd   %xmm1, %xmm15          # beta

    # After pushes: rbp points to old rbp, rbp+8 = return addr, rbp+16 = x, rbp+24 = y
    mov     16(%rbp), %r13         # r13 = x
    mov     24(%rbp), %r14         # r14 = y

    xor     %r15, %r15             # i = 0

.Lloop_i:
    cmp     %r12, %r15
    jge     .Lend

    # Process one row i = r15
    mov     %r15, %rax
    imul    %r12, %rax             # rax = i*n

    lea     (%rcx,%rax,8), %r10    # r10 = &A[i*n]
    lea     (%r8,%rax,8), %r11     # r11 = &B[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0    # sum_A = 0.0 (for tmp)
    vxorpd  %ymm1, %ymm1, %ymm1    # sum_B = 0.0 (for y)

    xor     %rbx, %rbx             # j = 0

.Lloop_j:
    cmp     %r12, %rbx
    jge     .Ldone_j

    # Check if we can do 4 elements at a time
    mov     %r12, %rax
    sub     %rbx, %rax
    cmp     $4, %rax
    jl      .Lscalar

    # Vectorized load of x[rbx..rbx+3]
    vmovupd (%r13,%rbx,8), %ymm2   # x[j..j+3]

    # A row vector load and multiply
    vmovupd (%r10,%rbx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    # B row vector load and multiply
    vmovupd (%r11,%rbx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    add     $4, %rbx
    jmp     .Lloop_j

.Lscalar:
    # Handle remaining elements one at a time
    vmovsd  (%r13,%rbx,8), %xmm2
    vmovsd  (%r10,%rbx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    vmovsd  (%r11,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    inc     %rbx
    cmp     %r12, %rbx
    jl      .Lscalar

.Ldone_j:
    # Horizontal add of ymm0 and ymm1 to get scalar sum
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm0, %xmm5, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm1, %xmm5, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # tmp[i] = sum_A
    mov     %r15, %rax
    vmovsd  %xmm0, (%r9,%rax,8)

    # y[i] = alpha * sum_A + beta * sum_B
    vmulsd  %xmm14, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0

    mov     %r15, %rax
    vmovsd  %xmm0, (%r14,%rax,8)

    inc     %r15
    jmp     .Lloop_i

.Lend:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   gesummv, .-gesummv
