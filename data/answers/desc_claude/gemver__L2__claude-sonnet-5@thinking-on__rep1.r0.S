# gemver: A = A + u1*v1^T + u2*v2^T ; x = x + beta*A^T*y + z ; w = w + alpha*A*x
# SysV AMD64 ABI.
#
# Incoming registers:
#   rdi = n
#   xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   stack: w, x, y, z
#
# Persistent register assignment used throughout the function:
#   r15 = n
#   r14 = A
#   r13 = u1
#   r12 = v1
#   r11 = u2
#   r10 = v2
#   r9  = w
#   r8  = x
#   rbx = y
#   rbp = z
#   rsi = temp buffer (n doubles) on stack
#   ymm14 = alpha broadcast, ymm15 = beta broadcast

    .text
    .globl gemver
    .type gemver,@function
gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15          # n
    mov     %rsi, %r14          # A
    mov     %rdx, %r13          # u1
    mov     %rcx, %r12          # v1
    mov     %r8,  %r11          # u2
    mov     %r9,  %r10          # v2
    mov     56(%rsp), %r9       # w
    mov     64(%rsp), %r8       # x
    mov     72(%rsp), %rbx      # y
    mov     80(%rsp), %rbp      # z

    vbroadcastsd %xmm0, %ymm14  # alpha
    vbroadcastsd %xmm1, %ymm15  # beta

    # allocate temp buffer of n doubles on the stack, 32-byte rounded
    mov     %r15, %rax
    shl     $3, %rax
    add     $31, %rax
    and     $-32, %rax
    sub     %rax, %rsp
    mov     %rsp, %rsi          # temp buffer pointer

    # ---------------- Step 1: A = A + u1*v1^T + u2*v2^T ----------------
    xor     %rax, %rax          # i = 0
s1_outer:
    cmp     %r15, %rax
    jge     s1_outer_end

    mov     %rax, %rdi
    imul    %r15, %rdi
    shl     $3, %rdi
    lea     (%r14,%rdi), %rcx   # row pointer A + i*n*8

    vbroadcastsd (%r13,%rax,8), %ymm0   # u1[i]
    vbroadcastsd (%r11,%rax,8), %ymm1   # u2[i]

    mov     %r15, %rdi
    and     $-4, %rdi           # n4
    xor     %rdx, %rdx          # j = 0
s1_vec:
    cmp     %rdi, %rdx
    jge     s1_vec_end
    vmovupd (%r12,%rdx,8), %ymm2
    vmovupd (%r10,%rdx,8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd (%rcx,%rdx,8), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rdx,8)
    add     $4, %rdx
    jmp     s1_vec
s1_vec_end:
s1_scalar:
    cmp     %r15, %rdx
    jge     s1_scalar_end
    vmovsd  (%r12,%rdx,8), %xmm2
    vmovsd  (%r10,%rdx,8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  (%rcx,%rdx,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rdx,8)
    inc     %rdx
    jmp     s1_scalar
s1_scalar_end:
    inc     %rax
    jmp     s1_outer
s1_outer_end:

    # ---------------- Step 2: x = x + beta*A^T*y + z --------------------
    # 2a: zero temp buffer
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %r15, %rdi
    and     $-4, %rdi
    xor     %rdx, %rdx
s2_zero_vec:
    cmp     %rdi, %rdx
    jge     s2_zero_vec_end
    vmovupd %ymm0, (%rsi,%rdx,8)
    add     $4, %rdx
    jmp     s2_zero_vec
s2_zero_vec_end:
s2_zero_scalar:
    cmp     %r15, %rdx
    jge     s2_zero_scalar_end
    vmovsd  %xmm0, (%rsi,%rdx,8)
    inc     %rdx
    jmp     s2_zero_scalar
s2_zero_scalar_end:

    # 2b: temp[j] += A[i][j]*y[i] for all i,j
    xor     %rax, %rax          # i = 0
s2_outer:
    cmp     %r15, %rax
    jge     s2_outer_end

    mov     %rax, %rdi
    imul    %r15, %rdi
    shl     $3, %rdi
    lea     (%r14,%rdi), %rcx   # row pointer

    vbroadcastsd (%rbx,%rax,8), %ymm0   # y[i]

    mov     %r15, %rdi
    and     $-4, %rdi
    xor     %rdx, %rdx
s2_vec:
    cmp     %rdi, %rdx
    jge     s2_vec_end
    vmovupd (%rcx,%rdx,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd (%rsi,%rdx,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rdx,8)
    add     $4, %rdx
    jmp     s2_vec
s2_vec_end:
s2_scalar:
    cmp     %r15, %rdx
    jge     s2_scalar_end
    vmovsd  (%rcx,%rdx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rsi,%rdx,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,%rdx,8)
    inc     %rdx
    jmp     s2_scalar
s2_scalar_end:
    inc     %rax
    jmp     s2_outer
s2_outer_end:

    # 2c: x[j] += beta*temp[j] + z[j]
    mov     %r15, %rdi
    and     $-4, %rdi
    xor     %rdx, %rdx
s2_fin_vec:
    cmp     %rdi, %rdx
    jge     s2_fin_vec_end
    vmovupd (%rsi,%rdx,8), %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd (%rbp,%rdx,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd (%r8,%rdx,8), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rdx,8)
    add     $4, %rdx
    jmp     s2_fin_vec
s2_fin_vec_end:
s2_fin_scalar:
    cmp     %r15, %rdx
    jge     s2_fin_scalar_end
    vmovsd  (%rsi,%rdx,8), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmovsd  (%rbp,%rdx,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  (%r8,%rdx,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rdx,8)
    inc     %rdx
    jmp     s2_fin_scalar
s2_fin_scalar_end:

    # ---------------- Step 3: w = w + alpha*A*x -------------------------
    xor     %rax, %rax          # i = 0
s3_outer:
    cmp     %r15, %rax
    jge     s3_outer_end

    mov     %rax, %rdi
    imul    %r15, %rdi
    shl     $3, %rdi
    lea     (%r14,%rdi), %rcx   # row pointer

    vxorpd  %ymm2, %ymm2, %ymm2 # accumulator

    mov     %r15, %rdi
    and     $-4, %rdi
    xor     %rdx, %rdx
s3_vec:
    cmp     %rdi, %rdx
    jge     s3_vec_end
    vmovupd (%rcx,%rdx,8), %ymm3
    vmovupd (%r8,%rdx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm4, %ymm2
    add     $4, %rdx
    jmp     s3_vec
s3_vec_end:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
s3_scalar:
    cmp     %r15, %rdx
    jge     s3_scalar_end
    vmovsd  (%rcx,%rdx,8), %xmm3
    vmovsd  (%r8,%rdx,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm2
    inc     %rdx
    jmp     s3_scalar
s3_scalar_end:
    vmulsd  %xmm14, %xmm2, %xmm2
    vmovsd  (%r9,%rax,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)
    inc     %rax
    jmp     s3_outer
s3_outer_end:

    # deallocate temp buffer
    mov     %r15, %rax
    shl     $3, %rax
    add     $31, %rax
    and     $-32, %rax
    add     %rax, %rsp

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemver, .-gemver
