.globl gesummv
.type gesummv, @function
gesummv:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                # align stack to 16 bytes

    vmovsd  %xmm0, %xmm2            # save alpha in xmm2
    vmovsd  %xmm1, %xmm3            # save beta in xmm3

    mov     %rdi, %r12              # r12 = n
    mov     %r8, %r14               # r14 = x
    mov     %r9, %r15               # r15 = y
    mov     %rdx, %rbp              # rbp = B
    # rsi = A, rcx = tmp

    lea     (%r12,%r12,1), %r11     # r11 = n*2
    shl     $3, %r11                # r11 = n*8 (row stride in bytes)

    # ---------- Compute tmp = A * x ----------
    mov     %rsi, %rdi              # rdi = current row of A
    mov     %rcx, %r13              # r13 = tmp (save for later)
    xor     %rbx, %rbx              # i = 0

.Louter_A:
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0
    xor     %rcx, %rcx              # j = 0

    mov     %r12, %rdx
    shr     $2, %rdx                # rdx = n/4
    test    %rdx, %rdx
    jz      .Lscalar_A

.Lvec_loop_A:
    vmovupd (%rdi,%rcx,8), %ymm1    # load 4 elements from A row
    vmovupd (%r14,%rcx,8), %ymm2    # load 4 elements from x
    vmulpd  %ymm2, %ymm1, %ymm1     # multiply
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $4, %rcx
    dec     %rdx
    jnz     .Lvec_loop_A

.Lscalar_A:
    cmp     %r12, %rcx
    jge     .Lhsum_A
    vmovsd  (%rdi,%rcx,8), %xmm1
    vmulsd  (%r14,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate into low lane
    inc     %rcx
    jmp     .Lscalar_A

.Lhsum_A:
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # add low and high
    vmovhlps %xmm0, %xmm0, %xmm1    # high 64 bits of xmm0
    vaddsd  %xmm1, %xmm0, %xmm0     # final sum in xmm0
    vmovsd  %xmm0, (%r13,%rbx,8)    # store to tmp[i]

    add     %r11, %rdi              # next row of A
    inc     %rbx
    cmp     %r12, %rbx
    jl      .Louter_A

    # ---------- Compute y = B * x ----------
    mov     %rbp, %rdi              # rdi = current row of B
    xor     %rbx, %rbx              # i = 0

.Louter_B:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rcx, %rcx

    mov     %r12, %rdx
    shr     $2, %rdx
    test    %rdx, %rdx
    jz      .Lscalar_B

.Lvec_loop_B:
    vmovupd (%rdi,%rcx,8), %ymm1
    vmovupd (%r14,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rcx
    dec     %rdx
    jnz     .Lvec_loop_B

.Lscalar_B:
    cmp     %r12, %rcx
    jge     .Lhsum_B
    vmovsd  (%rdi,%rcx,8), %xmm1
    vmulsd  (%r14,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rcx
    jmp     .Lscalar_B

.Lhsum_B:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovhlps %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rbx,8)    # store to y[i]

    add     %r11, %rdi
    inc     %rbx
    cmp     %r12, %rbx
    jl      .Louter_B

    # ---------- Final: y = alpha * tmp + beta * y ----------
    vbroadcastsd %xmm2, %ymm4       # ymm4 = alpha
    vbroadcastsd %xmm3, %ymm5       # ymm5 = beta

    mov     %r12, %rdx
    shr     $2, %rdx                # rdx = n/4
    test    %rdx, %rdx
    jz      .Lfinal_scalar
    xor     %rcx, %rcx              # byte offset

.Lfinal_vec_loop:
    vmovupd (%r13,%rcx), %ymm0      # load 4 tmp
    vmovupd (%r15,%rcx), %ymm1      # load 4 y
    vmulpd  %ymm4, %ymm0, %ymm0     # tmp * alpha
    vmulpd  %ymm5, %ymm1, %ymm1     # y * beta
    vaddpd  %ymm1, %ymm0, %ymm0     # alpha*tmp + beta*y
    vmovupd %ymm0, (%r15,%rcx)      # store to y
    add     $32, %rcx               # 4*8 bytes
    dec     %rdx
    jnz     .Lfinal_vec_loop

.Lfinal_scalar:
    mov     %rcx, %rbx
    shr     $3, %rbx                # element index

.Lfinal_scalar_loop:
    cmp     %r12, %rbx
    jge     .Ldone
    vmovsd  (%r13,%rbx,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0     # * alpha
    vmovsd  (%r15,%rbx,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1     # * beta
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rbx,8)
    inc     %rbx
    jmp     .Lfinal_scalar_loop

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size gesummv, .-gesummv
