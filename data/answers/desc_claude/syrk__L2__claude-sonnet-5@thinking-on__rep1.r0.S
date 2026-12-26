    .text
    .globl syrk
    .type syrk, @function
syrk:
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r8          # n
    mov %rsi, %r9          # m
    mov %rdx, %r10         # C
    mov %rcx, %r11         # A

    xor %rax, %rax         # i = 0
.Louter:
    cmp %r8, %rax
    jge .Ldone

    # Ai = A + i*m*8
    mov %rax, %r12
    imul %r9, %r12
    lea (%r11,%r12,8), %r12

    xor %rbx, %rbx         # j = 0
.Linner:
    cmp %rax, %rbx
    jg .Linner_done

    # Aj = A + j*m*8
    mov %rbx, %r13
    imul %r9, %r13
    lea (%r11,%r13,8), %r13

    xor %rcx, %rcx          # k = 0
    vxorpd %ymm2, %ymm2, %ymm2

.Lvec:
    mov %r9, %r14
    sub %rcx, %r14
    cmp $4, %r14
    jl .Lvec_done
    vmovupd (%r12,%rcx,8), %ymm3
    vmovupd (%r13,%rcx,8), %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add $4, %rcx
    jmp .Lvec

.Lvec_done:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.Lscalar:
    cmp %r9, %rcx
    jge .Lscalar_done
    movsd (%r12,%rcx,8), %xmm3
    movsd (%r13,%rcx,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    inc %rcx
    jmp .Lscalar

.Lscalar_done:
    # C index = i*n + j
    mov %rax, %rcx
    imul %r8, %rcx
    add %rbx, %rcx
    lea (%r10,%rcx,8), %rcx

    movsd (%rcx), %xmm3
    mulsd %xmm1, %xmm3        # beta * C
    mulsd %xmm0, %xmm2        # alpha * dot
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rcx)

    inc %rbx
    jmp .Linner

.Linner_done:
    inc %rax
    jmp .Louter

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size syrk, .-syrk
