    .text
    .globl syrk
    .type syrk,@function
syrk:
    # Arguments (SysV AMD64):
    #   rdi = n
    #   rsi = m
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rdx = C
    #   rcx = A

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8          # r8 = n
    mov     %rsi, %r9          # r9 = m
    mov     %rdx, %r10         # r10 = C
    mov     %rcx, %r11         # r11 = A
    # alpha stays in xmm0, beta stays in xmm1 for the whole function

    xor     %r12, %r12         # i = 0

.Li_loop:
    cmp     %r8, %r12
    jge     .Ldone

    # Ai = A + i*m*8
    mov     %r12, %rax
    imul    %r9, %rax
    lea     (%r11,%rax,8), %r14   # r14 = Ai

    xor     %r13, %r13         # j = 0

.Lj_loop:
    cmp     %r12, %r13
    jg      .Lj_done            # stop when j > i

    # Aj = A + j*m*8
    mov     %r13, %rax
    imul    %r9, %rax
    lea     (%r11,%rax,8), %r15   # r15 = Aj

    vxorpd  %ymm2, %ymm2, %ymm2    # vector accumulator = 0
    xor     %rcx, %rcx             # k = 0

    mov     %r9, %rdx
    and     $-4, %rdx               # rdx = m rounded down to multiple of 4

.Lk_vec:
    cmp     %rdx, %rcx
    jge     .Lk_vec_done
    vmovupd (%r14,%rcx,8), %ymm3
    vmovupd (%r15,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    add     $4, %rcx
    jmp     .Lk_vec

.Lk_vec_done:
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2     # fold high half into low half (2 doubles)
    vhaddpd %xmm2, %xmm2, %xmm2     # horizontal add -> scalar sum in xmm2[0]

.Lk_scalar:
    cmp     %r9, %rcx
    jge     .Lk_done
    vmovsd  (%r14,%rcx,8), %xmm3
    vmovsd  (%r15,%rcx,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    inc     %rcx
    jmp     .Lk_scalar

.Lk_done:
    # idx = i*n + j ; address = C + idx*8
    mov     %r12, %rax
    imul    %r8, %rax
    add     %r13, %rax
    lea     (%r10,%rax,8), %rax

    vmovsd  (%rax), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6     # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * sum
    vaddsd  %xmm2, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax)

    inc     %r13
    jmp     .Lj_loop

.Lj_done:
    inc     %r12
    jmp     .Li_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size syrk, .-syrk
