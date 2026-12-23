    .text
    .globl syrk
    .type syrk, @function

syrk:
    # System V calling convention:
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
    # rdx = C, rcx = A
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                # align stack

    mov     %rdi, %r15              # n
    mov     %rsi, %r14              # m
    mov     %rdx, %r13              # C
    mov     %rcx, %r12              # A

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14      # alpha broadcast
    vbroadcastsd %xmm1, %ymm13      # beta broadcast

    # If beta != 0, multiply C by beta first (lower triangle)
    vxorpd  %xmm15, %xmm15, %xmm15
    vucomisd %xmm15, %xmm1
    je      .Lbeta_zero

    # Scale C's lower triangle by beta
    xor     %r10, %r10              # i = 0
.Lscale_c:
    mov     %r10, %rax
    inc     %rax                    # k = i+1 for width
    vxorpd  %ymm0, %ymm0, %ymm0
    cmp     $4, %rax
    jl      .Lscale_c_scalar

    # vectorized scale (4 doubles at a time)
    mov     %r10, %rbx
    imul    %r15, %rbx
    lea     (%r13,%rbx,8), %r11     # &C[i][0]
    xor     %r8, %r8
.Lscale_c_vec:
    cmp     %rax, %r8
    jge     .Lscale_c_done
    vmulpd  (%r11,%r8,8), %ymm13, %ymm0
    vmovupd %ymm0, (%r11,%r8,8)
    add     $4, %r8
    jmp     .Lscale_c_vec

.Lscale_c_scalar:
    mov     %r10, %rbx
    imul    %r15, %rbx
    lea     (%r13,%rbx,8), %r11     # &C[i][0]
    xor     %r8, %r8
.Lscale_c_scalar_loop:
    cmp     %rax, %r8
    jge     .Lscale_c_done
    movsd   (%r11,%r8,8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%r8,8)
    inc     %r8
    jmp     .Lscale_c_scalar_loop

.Lscale_c_done:
    inc     %r10
    cmp     %r15, %r10
    jl      .Lscale_c

.Lbeta_zero:
    # Now compute alpha * A * A^T for lower triangle
    xor     %r10, %r10              # i = 0
.Louter:
    cmp     %r15, %r10
    jge     .Ldone
    mov     %r10, %rbx
    inc     %rbx                    # i+1 = number of columns to update (j <= i)
    xor     %r11, %r11              # j = 0
.Linner:
    cmp     %rbx, %r11
    jge     .Louter_next

    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator
    xor     %r8, %r8                # k = 0
    mov     %r14, %r9               # m
    test    %r9, %r9
    jle     .Lstore

    # Check if we can use AVX2 4-lane dot product
    cmp     $4, %r9
    jl      .Ldot_scalar

    # Vectorized dot product (4 at a time)
    mov     %r10, %rax
    imul    %r14, %rax
    lea     (%r12,%rax,8), %rax    # &A[i][0]
    mov     %r11, %rcx
    imul    %r14, %rcx
    lea     (%r12,%rcx,8), %rcx    # &A[j][0]
    xor     %r8, %r8
.Ldot_vec:
    cmp     %r9, %r8
    jge     .Ldot_vec_done
    vmovupd (%rax,%r8,8), %ymm1
    vmovupd (%rcx,%r8,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $4, %r8
    jmp     .Ldot_vec

.Ldot_vec_done:
    # Horizontal sum of ymm0 (4 doubles)
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    # ymm0 now contains the sum in all lanes; take the low double
    vmovapd %ymm0, %ymm1

    # Add remaining scalar elements (m % 4)
    mov     %r9, %r8
    and     $3, %r8
    jz      .Lstore

    mov     %r10, %rax
    imul    %r14, %rax
    lea     (%r12,%rax,8), %rax
    mov     %r11, %rcx
    imul    %r14, %rcx
    lea     (%r12,%rcx,8), %rcx
    mov     %r9, %rdx
    sub     %r8, %rdx               # start index for remaining
    vxorpd  %xmm1, %xmm1, %xmm1
.Ldot_scalar_rem_loop:
    cmp     %r9, %rdx
    jge     .Ldot_scalar_rem_done
    movsd   (%rax,%rdx,8), %xmm2
    mulsd   (%rcx,%rdx,8), %xmm2
    addsd   %xmm2, %xmm1
    inc     %rdx
    jmp     .Ldot_scalar_rem_loop

.Ldot_scalar_rem_done:
    addsd   %xmm1, %xmm0
    jmp     .Lstore

.Ldot_scalar:
    # Fully scalar dot product
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %r10, %rax
    imul    %r14, %rax
    lea     (%r12,%rax,8), %rax
    mov     %r11, %rcx
    imul    %r14, %rcx
    lea     (%r12,%rcx,8), %rcx
    xor     %r8, %r8
.Ldot_scalar_loop:
    cmp     %r9, %r8
    jge     .Lstore
    movsd   (%rax,%r8,8), %xmm1
    mulsd   (%rcx,%r8,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %r8
    jmp     .Ldot_scalar_loop

.Lstore:
    # result = alpha * dot + C[i][j]
    vmovapd %xmm0, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm2
    mov     %r10, %rax
    imul    %r15, %rax
    add     %r11, %rax
    lea     (%r13,%rax,8), %rdx
    movsd   (%rdx), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdx)

    inc     %r11
    jmp     .Linner

.Louter_next:
    inc     %r10
    jmp     .Louter

.Ldone:
    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size syrk, .-syrk
