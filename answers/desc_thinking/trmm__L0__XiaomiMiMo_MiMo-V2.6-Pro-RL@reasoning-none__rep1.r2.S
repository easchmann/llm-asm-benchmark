.text
.globl trmm
.type trmm, @function

trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # m
    mov %rsi, %r13        # n
    mov %rdx, %r14        # A
    mov %rcx, %r15        # B

    vbroadcastsd %xmm0, %ymm1

    mov %r12, %r8
    dec %r8                # i = m-1

.outer_loop:
    test %r8, %r8
    js .done_outer

    mov %r8, %rax
    imul %r13, %rax
    lea (%r15, %rax, 8), %r9      # r9 = &B[i][0]

    lea (%r14, %r8, 8), %r10      # r10 = &A[0][i]

    mov %r8, %rbx
    inc %rbx                       # k = i+1

.inner_loop:
    cmp %r12, %rbx
    jge .done_inner

    mov %rbx, %rdx
    imul %r13, %rdx
    lea (%r15, %rdx, 8), %rdx     # rdx = &B[k][0]

    vbroadcastsd (%r10), %ymm2
    vmovsd (%r10), %xmm4

    xor %ecx, %ecx

.column_loop_v:
    mov %r13, %rax
    sub %rcx, %rax
    cmp $4, %rax
    jl .column_loop_s

    vmovupd (%rdx, %rcx, 8), %ymm5
    vmovupd (%r9,  %rcx, 8), %ymm3
    vmulpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm3, %ymm5, %ymm3
    vmovupd %ymm3, (%r9, %rcx, 8)

    add $4, %rcx
    jmp .column_loop_v

.column_loop_s:
    cmp %rcx, %r13
    je .next_k

    vmovsd (%rdx, %rcx, 8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd (%r9,  %rcx, 8), %xmm5, %xmm5
    vmovsd %xmm5, (%r9, %rcx, 8)

    inc %rcx
    jmp .column_loop_s

.next_k:
    lea (%r10, %r12, 8), %r10
    inc %rbx
    jmp .inner_loop

.done_inner:
    xor %ecx, %ecx

.scale_loop_v:
    mov %r13, %rax
    sub %rcx, %rax
    cmp $4, %rax
    jl .scale_loop_s

    vmovupd (%r9, %rcx, 8), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r9, %rcx, 8)

    add $4, %rcx
    jmp .scale_loop_v

.scale_loop_s:
    cmp %rcx, %r13
    je .next_i

    vmovsd (%r9, %rcx, 8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r9, %rcx, 8)

    inc %rcx
    jmp .scale_loop_s

.next_i:
    dec %r8
    jmp .outer_loop

.done_outer:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size trmm, .-trmm
