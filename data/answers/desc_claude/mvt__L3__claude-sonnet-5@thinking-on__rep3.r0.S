    .text
    .globl mvt
    .type mvt, @function
mvt:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Arguments:
    #   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    mov     %rdi, %rbx      # rbx = n
    mov     %rsi, %r12      # r12 = x1
    mov     %rdx, %r13      # r13 = x2
    mov     %rcx, %r14      # r14 = y_1
    mov     %r8,  %r15      # r15 = y_2
    mov     %r9,  %rbp      # rbp = A

    mov     %rbx, %r8
    and     $-4, %r8        # r8 = n rounded down to multiple of 4

    # -------------------------------------------------------
    # First loop: x1[i] += sum_j A[i*n+j] * y_1[j]
    # -------------------------------------------------------
    mov     %rbp, %r11      # r11 = current row pointer in A, starts at A
    xor     %r10, %r10      # r10 = i
.L1_loop_i:
    cmp     %rbx, %r10
    jge     .L1_done

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator vector = 0
    xor     %rcx, %rcx            # j = 0
.L1_vec:
    cmp     %r8, %rcx
    jge     .L1_hsum
    vmovupd (%r11,%rcx,8), %ymm1
    vmovupd (%r14,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rcx
    jmp     .L1_vec
.L1_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = horizontal sum
.L1_rem:
    cmp     %rbx, %rcx
    jge     .L1_store
    movsd   (%r11,%rcx,8), %xmm1
    movsd   (%r14,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .L1_rem
.L1_store:
    movsd   (%r12,%r10,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%r10,8)

    lea     (%r11,%rbx,8), %r11     # advance to next row (A + n doubles)
    inc     %r10
    jmp     .L1_loop_i
.L1_done:

    # -------------------------------------------------------
    # Second loop: x2[i] += sum_j A[j*n+i] * y_2[j]
    # Implemented as: for each row j, x2[:] += A[j,:] * y_2[j]
    # -------------------------------------------------------
    mov     %rbp, %r11      # r11 = current row pointer in A, starts at A
    xor     %r9, %r9        # r9 = j
.L2_loop_j:
    cmp     %rbx, %r9
    jge     .L2_done

    vbroadcastsd (%r15,%r9,8), %ymm3   # broadcast y_2[j]

    xor     %rcx, %rcx                 # i = 0
.L2_vec:
    cmp     %r8, %rcx
    jge     .L2_rem
    vmovupd (%r11,%rcx,8), %ymm1       # A[j,i..i+3]
    vmovupd (%r13,%rcx,8), %ymm0       # x2[i..i+3]
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rcx,8)
    add     $4, %rcx
    jmp     .L2_vec
.L2_rem:
    cmp     %rbx, %rcx
    jge     .L2_i_done
    movsd   (%r11,%rcx,8), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   (%r13,%rcx,8), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%rcx,8)
    inc     %rcx
    jmp     .L2_rem
.L2_i_done:
    lea     (%r11,%rbx,8), %r11        # advance to next row
    inc     %r9
    jmp     .L2_loop_j
.L2_done:

    vzeroupper

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size mvt, .-mvt
