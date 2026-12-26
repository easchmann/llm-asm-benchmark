    .text
    .globl atax
    .type atax,@function

atax:
    # Arguments (SysV AMD64):
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = x
    #   r8  = y
    #   r9  = tmp
    #
    # Callee-saved registers we use: r12, r13
    push    %r12
    push    %r13

    # -----------------------------------------------------------
    # Step 1: y[j] = 0 for j = 0 .. n-1
    # -----------------------------------------------------------
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
.zero_y_loop:
    cmp     %rsi, %rax
    jge     .zero_y_done
    movsd   %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .zero_y_loop
.zero_y_done:

    # -----------------------------------------------------------
    # Step 2: tmp[i] = sum_j A[i*n+j] * x[j]   for i = 0 .. m-1
    # -----------------------------------------------------------
    xor     %r10, %r10        # r10 = i
.row1_loop:
    cmp     %rdi, %r10
    jge     .row1_done

    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator (vector of 4 doubles)

    mov     %r10, %r11
    imul    %rsi, %r11              # r11 = i*n
    lea     (%rdx,%r11,8), %r12     # r12 = &A[i*n]  (row pointer)

    mov     %rsi, %r13
    and     $-4, %r13                # r13 = n rounded down to multiple of 4

    xor     %rax, %rax               # j = 0
.dot_vec_loop:
    cmp     %r13, %rax
    jge     .dot_vec_done
    vmovupd (%r12,%rax,8), %ymm2
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     $4, %rax
    jmp     .dot_vec_loop
.dot_vec_done:

    # horizontal reduce ymm1 -> scalar in xmm1
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # remainder scalar loop
.dot_scalar_loop:
    cmp     %rsi, %rax
    jge     .dot_scalar_done
    movsd   (%r12,%rax,8), %xmm6
    mulsd   (%rcx,%rax,8), %xmm6
    addsd   %xmm6, %xmm1
    inc     %rax
    jmp     .dot_scalar_loop
.dot_scalar_done:

    movsd   %xmm1, (%r9,%r10,8)   # tmp[i] = sum

    inc     %r10
    jmp     .row1_loop
.row1_done:

    # -----------------------------------------------------------
    # Step 3: y[j] += A[i*n+j] * tmp[i]   for all i, j
    # -----------------------------------------------------------
    xor     %r10, %r10        # r10 = i
.row2_loop:
    cmp     %rdi, %r10
    jge     .row2_done

    movsd   (%r9,%r10,8), %xmm0     # tmp[i]
    vbroadcastsd %xmm0, %ymm0        # broadcast tmp[i] into all 4 lanes

    mov     %r10, %r11
    imul    %rsi, %r11
    lea     (%rdx,%r11,8), %r12     # row pointer for A[i*n ...]

    mov     %rsi, %r13
    and     $-4, %r13

    xor     %rax, %rax
.col_vec_loop:
    cmp     %r13, %rax
    jge     .col_vec_done
    vmovupd (%r12,%rax,8), %ymm2    # A[i*n+j .. +3]
    vmovupd (%r8,%rax,8), %ymm3     # y[j .. j+3]
    vmulpd  %ymm2, %ymm0, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    add     $4, %rax
    jmp     .col_vec_loop
.col_vec_done:

.col_scalar_loop:
    cmp     %rsi, %rax
    jge     .col_scalar_done
    movsd   (%r12,%rax,8), %xmm5
    mulsd   %xmm0, %xmm5
    addsd   (%r8,%rax,8), %xmm5
    movsd   %xmm5, (%r8,%rax,8)
    inc     %rax
    jmp     .col_scalar_loop
.col_scalar_done:

    inc     %r10
    jmp     .row2_loop
.row2_done:

    pop     %r13
    pop     %r12
    ret

    .size atax, .-atax
