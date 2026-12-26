    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* stack args now: A=56(%rsp), B=64(%rsp), F=72(%rsp),
       C=80(%rsp), D=88(%rsp), G=96(%rsp) */

    /* ============ E = A * B ============
       p = ni (rdi), r = nk (rdx), q = nj (rsi) */
    mov     56(%rsp), %r14      # Y row ptr = A
    mov     64(%rsp), %r12      # Z base    = B
    mov     %r9, %r13           # X row ptr = E
    mov     %rsi, %r10
    and     $-4, %r10           # q & -4
    xor     %ebx, %ebx          # i = 0
.L1_i:
    vxorpd  %ymm1, %ymm1, %ymm1 # zero row i of X
    xor     %eax, %eax
.L1_zv:
    cmp     %r10, %rax
    jge     .L1_zs
    vmovupd %ymm1, (%r13,%rax,8)
    add     $4, %rax
    jmp     .L1_zv
.L1_zs:
    cmp     %rsi, %rax
    jge     .L1_k0
    vmovsd  %xmm1, (%r13,%rax,8)
    inc     %rax
    jmp     .L1_zs
.L1_k0:
    xor     %ebp, %ebp          # k = 0
    mov     %r12, %r15          # Z row ptr = Z
.L1_k:
    cmp     %rdx, %rbp          # k < r ?
    jge     .L1_in
    vbroadcastsd (%r14,%rbp,8), %ymm0   # Y[i][k]
    xor     %eax, %eax
.L1_jv:
    cmp     %r10, %rax
    jge     .L1_js
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    add     $4, %rax
    jmp     .L1_jv
.L1_js:
    cmp     %rsi, %rax
    jge     .L1_kn
    vmovsd  (%r15,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    inc     %rax
    jmp     .L1_js
.L1_kn:
    inc     %rbp
    lea     (%r15,%rsi,8), %r15 # next row of Z
    jmp     .L1_k
.L1_in:
    inc     %rbx
    lea     (%r13,%rsi,8), %r13 # next row of X
    lea     (%r14,%rdx,8), %r14 # next row of Y
    cmp     %rdi, %rbx
    jl      .L1_i

    /* ============ F = C * D ============
       p = nj (rsi), r = nm (r8), q = nl (rcx) */
    mov     80(%rsp), %r14      # Y row ptr = C
    mov     88(%rsp), %r12      # Z base    = D
    mov     72(%rsp), %r13      # X row ptr = F
    mov     %rcx, %r10
    and     $-4, %r10
    xor     %ebx, %ebx
.L2_i:
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %eax, %eax
.L2_zv:
    cmp     %r10, %rax
    jge     .L2_zs
    vmovupd %ymm1, (%r13,%rax,8)
    add     $4, %rax
    jmp     .L2_zv
.L2_zs:
    cmp     %rcx, %rax
    jge     .L2_k0
    vmovsd  %xmm1, (%r13,%rax,8)
    inc     %rax
    jmp     .L2_zs
.L2_k0:
    xor     %ebp, %ebp
    mov     %r12, %r15
.L2_k:
    cmp     %r8, %rbp
    jge     .L2_in
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xor     %eax, %eax
.L2_jv:
    cmp     %r10, %rax
    jge     .L2_js
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    add     $4, %rax
    jmp     .L2_jv
.L2_js:
    cmp     %rcx, %rax
    jge     .L2_kn
    vmovsd  (%r15,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    inc     %rax
    jmp     .L2_js
.L2_kn:
    inc     %rbp
    lea     (%r15,%rcx,8), %r15
    jmp     .L2_k
.L2_in:
    inc     %rbx
    lea     (%r13,%rcx,8), %r13
    lea     (%r14,%r8,8), %r14
    cmp     %rsi, %rbx
    jl      .L2_i

    /* ============ G = E * F ============
       p = ni (rdi), r = nj (rsi), q = nl (rcx) */
    mov     %r9, %r14           # Y row ptr = E
    mov     72(%rsp), %r12      # Z base    = F
    mov     96(%rsp), %r13      # X row ptr = G
    mov     %rcx, %r10
    and     $-4, %r10
    xor     %ebx, %ebx
.L3_i:
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %eax, %eax
.L3_zv:
    cmp     %r10, %rax
    jge     .L3_zs
    vmovupd %ymm1, (%r13,%rax,8)
    add     $4, %rax
    jmp     .L3_zv
.L3_zs:
    cmp     %rcx, %rax
    jge     .L3_k0
    vmovsd  %xmm1, (%r13,%rax,8)
    inc     %rax
    jmp     .L3_zs
.L3_k0:
    xor     %ebp, %ebp
    mov     %r12, %r15
.L3_k:
    cmp     %rsi, %rbp
    jge     .L3_in
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xor     %eax, %eax
.L3_jv:
    cmp     %r10, %rax
    jge     .L3_js
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    add     $4, %rax
    jmp     .L3_jv
.L3_js:
    cmp     %rcx, %rax
    jge     .L3_kn
    vmovsd  (%r15,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    inc     %rax
    jmp     .L3_js
.L3_kn:
    inc     %rbp
    lea     (%r15,%rcx,8), %r15
    jmp     .L3_k
.L3_in:
    inc     %rbx
    lea     (%r13,%rcx,8), %r13
    lea     (%r14,%rsi,8), %r14
    cmp     %rdi, %rbx
    jl      .L3_i

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret
    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
