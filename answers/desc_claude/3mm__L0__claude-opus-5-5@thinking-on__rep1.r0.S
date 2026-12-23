    .text
    .globl mm3
    .type mm3, @function

# MATMUL M, N, K, AP, BP, CP, ID
#   CP[M x N] = AP[M x K] * BP[K x N], all row-major
.macro MATMUL M, N, K, AP, BP, CP, ID
    mov     \M, %r8
    mov     \N, %r9
    mov     \K, %r10
    mov     \AP, %r11
    mov     \BP, %r12
    mov     \CP, %r13
    mov     %r9, %rbx
    and     $-4, %rbx              # N rounded down to multiple of 4
    lea     (,%r9,8), %rbp         # N*8
    lea     (,%r10,8), %rdx        # K*8
.Lrow\ID:
    # zero row of C
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax
    cmp     %rbx, %rax
    jge     .Lzt\ID
.Lzv\ID:
    vmovupd %ymm0, (%r13,%rax,8)
    add     $4, %rax
    cmp     %rbx, %rax
    jl      .Lzv\ID
.Lzt\ID:
    cmp     %r9, %rax
    jge     .Lzd\ID
.Lzs\ID:
    vmovsd  %xmm0, (%r13,%rax,8)
    inc     %rax
    cmp     %r9, %rax
    jl      .Lzs\ID
.Lzd\ID:
    xor     %r14d, %r14d           # k = 0
    mov     %r12, %r15             # B row pointer
.Lk\ID:
    vbroadcastsd (%r11,%r14,8), %ymm1
    xor     %eax, %eax
    cmp     %rbx, %rax
    jge     .Lvt\ID
.Lv\ID:
    vmulpd  (%r15,%rax,8), %ymm1, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    add     $4, %rax
    cmp     %rbx, %rax
    jl      .Lv\ID
.Lvt\ID:
    cmp     %r9, %rax
    jge     .Lvd\ID
.Ls\ID:
    vmulsd  (%r15,%rax,8), %xmm1, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    inc     %rax
    cmp     %r9, %rax
    jl      .Ls\ID
.Lvd\ID:
    add     %rbp, %r15
    inc     %r14
    cmp     %r10, %r14
    jl      .Lk\ID
    add     %rdx, %r11
    add     %rbp, %r13
    dec     %r8
    jnz     .Lrow\ID
.endm

mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $56, %rsp
    # stack args now: A=112, B=120, F=128, C=136, D=144, G=152
    mov     %rdi, 0(%rsp)          # ni
    mov     %rsi, 8(%rsp)          # nj
    mov     %rdx, 16(%rsp)         # nk
    mov     %rcx, 24(%rsp)         # nl
    mov     %r8, 32(%rsp)          # nm
    mov     %r9, 40(%rsp)          # E

    # E = A * B   (ni x nj, K = nk)
    MATMUL  0(%rsp), 8(%rsp), 16(%rsp), 112(%rsp), 120(%rsp), 40(%rsp), 1
    # F = C * D   (nj x nl, K = nm)
    MATMUL  8(%rsp), 24(%rsp), 32(%rsp), 136(%rsp), 144(%rsp), 128(%rsp), 2
    # G = E * F   (ni x nl, K = nj)
    MATMUL  0(%rsp), 24(%rsp), 8(%rsp), 40(%rsp), 128(%rsp), 152(%rsp), 3

    vzeroupper
    add     $56, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
