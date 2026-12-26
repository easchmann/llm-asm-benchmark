    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Arguments:
    # RDI = tsteps
    # RSI = n
    # RDX = A
    # RCX = B

    # R8 = row stride in bytes (n * 8)
    mov     %rsi, %r8
    shl     $3, %r8

    # R9 = interior count (n - 2)
    mov     %rsi, %r9
    sub     $2, %r9

    # Load constant 0.2 into YMM15
    movabs  $0x3FC999999999999A, %r10
    movq    %r10, %xmm15
    vbroadcastsd %xmm15, %ymm15

    # RBX = tstep counter
    xor     %rbx, %rbx

outer_loop:
    cmp     %rdi, %rbx
    jge     exit

    # R11 = row counter i (1 to n-2)
    mov     $1, %r11

row_loop:
    lea     -1(%rsi), %r10      # r10 = n-1
    cmp     %r10, %r11
    jge     next_tstep

    # ---------------------------------------------------------------
    # Pass 1: compute B[i][j] from A  for j = 1 .. n-2
    # ---------------------------------------------------------------

    # RAX = pointer to A[i][0]
    mov     %r11, %rax
    imul    %r8, %rax
    add     %rdx, %rax

    # R13 = pointer to B[i][0]
    mov     %r11, %r13
    imul    %r8, %r13
    add     %rcx, %r13

    # R15 = current byte offset within row (starts at 8 for column 1)
    mov     $8, %r15

    # R12 = last vector start offset = row_stride - 24
    # (vectors start at 8 and cover 32 bytes each)
    lea     -24(%r8), %r12

pass1_loop:
    cmp     %r12, %r15
    jg      pass1_tail

    # YMM1 = A[i-1][j..j+3]  (top)
    vmovupd -8(%rax, %r8), %ymm1
    # YMM1 += A[i][j..j+3]  (center)
    vaddpd  (%rax, %r15), %ymm1, %ymm1
    # YMM1 += A[i][j-1..j+2]  (left)
    vaddpd  -8(%rax, %r15), %ymm1, %ymm1
    # YMM1 += A[i][j+1..j+4]  (right)
    vaddpd  8(%rax, %r15), %ymm1, %ymm1
    # YMM1 += A[i+1][j..j+3]  (bottom)
    vaddpd  8(%rax, %r8), %ymm1, %ymm1

    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%r13, %r15)

    add     $32, %r15
    jmp     pass1_loop

pass1_tail:
    # Compute remaining scalar columns j from current offset
    mov     %r15, %r10
    sub     $8, %r10            # r10 = (j-1)*8
pass1_tail_loop:
    add     $8, %r10
    cmp     %r8, %r10
    jge     pass1_done

    movsd   %xmm0, %xmm0        # keep xmm0 zeroed-safe; not strictly needed

    movsd   -8(%rax, %r8, 1), %xmm1
    addsd   (%rax, %r10), %xmm1
    addsd   -8(%rax, %r10), %xmm1
    addsd   8(%rax, %r10), %xmm1
    addsd   8(%rax, %r8, 1), %xmm1
    mulsd   %xmm15, %xmm1
    movsd   %xmm1, (%r13, %r10)

    jmp     pass1_tail_loop

pass1_done:

    # ---------------------------------------------------------------
    # Pass 2: compute A[i][j] from B  for j = 1 .. n-2
    # ---------------------------------------------------------------

    # R14 = pointer to B[i][0]
    mov     %r13, %r14

    # R10 = pointer to A[i][0]
    mov     %rax, %r10

    # Reset column offset
    mov     $8, %r15

pass2_loop:
    cmp     %r12, %r15
    jg      pass2_tail

    vmovupd -8(%r14, %r8), %ymm1
    vaddpd  (%r14, %r15), %ymm1, %ymm1
    vaddpd  -8(%r14, %r15), %ymm1, %ymm1
    vaddpd  8(%r14, %r15), %ymm1, %ymm1
    vaddpd  8(%r14, %r8), %ymm1, %ymm1

    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%r10, %r15)

    add     $32, %r15
    jmp     pass2_loop

pass2_tail:
    mov     %r15, %r12
    sub     $8, %r12
pass2_tail_loop:
    add     $8, %r12
    cmp     %r8, %r12
    jge     pass2_done

    movsd   -8(%r14, %r8, 1), %xmm1
    addsd   (%r14, %r12), %xmm1
    addsd   -8(%r14, %r12), %xmm1
    addsd   8(%r14, %r12), %xmm1
    addsd   8(%r14, %r8, 1), %xmm1
    mulsd   %xmm15, %xmm1
    movsd   %xmm1, (%r10, %r12)

    jmp     pass2_tail_loop

pass2_done:

    inc     %r11
    jmp     row_loop

next_tstep:
    inc     %rbx
    jmp     outer_loop

exit:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
