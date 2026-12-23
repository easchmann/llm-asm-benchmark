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

    vbroadcastsd %xmm0, %ymm1   # ymm1 = [alpha]*4

    mov %r12, %r8
    dec %r8                # i = m-1

.Louter:
    test %r8, %r8
    js .Ldone

    # r9 = &B[i][0]
    mov %r8, %rax
    imul %r13, %rax
    lea (%r15, %rax, 8), %r9

    # k starts at i+1
    mov %r8, %rbx
    inc %rbx

    # r10 = &A[(i+1)*m + i]
    mov %rbx, %rax
    imul %r12, %rax
    add %r8, %rax
    lea (%r14, %rax, 8), %r10

.Linner:
    cmp %r12, %rbx
    jge .Linner_done

    # rdx = &B[k][0]
    mov %rbx, %rdx
    imul %r13, %rdx
    lea (%r15, %rdx, 8), %rdx

    vbroadcastsd (%r10), %ymm2
    vmovsd (%r10), %xmm4

    xor %ecx, %ecx

.Lvec:
    mov %r13, %rax
    sub %rcx, %rax
    cmp $4, %rax
    jl .Ltail

    vmovupd (%rdx, %rcx, 8), %ymm5
    vmovupd (%r9,  %rcx, 8), %ymm3
    vmulpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%r9, %rcx, 8)

    add $4, %rcx
    jmp .Lvec

.Ltail:
    cmp %rcx, %r13
    je .Lnext_k

    vmovsd (%rdx, %rcx, 8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd (%r9,  %rcx, 8), %xmm5, %xmm5
    vmovsd %xmm5, (%r9, %rcx, 8)

    inc %rcx
    jmp .Ltail

.Lnext_k:
    lea (%r10, %r12, 8), %r10
    inc %rbx
    jmp .Linner

.Linner_done:
    xor %ecx, %ecx

.Lscale_v:
    mov %r13, %rax
    sub %rcx, %rax
    cmp $4, %rax
    jl .Lscale_s

    vmovupd (%r9, %rcx, 8), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r9, %rcx, 8)

    add $4, %rcx
    jmp .Lscale_v

.Lscale_s:
    cmp %rcx, %r13
    je .Lnext_i

    vmovsd (%r9, %rcx, 8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r9, %rcx, 8)

    inc %rcx
    jmp .Lscale_s

.Lnext_i:
    dec %r8
    jmp .Louter

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size trmm, .-trmm
