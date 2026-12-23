    .text
    .globl mvt
    .p2align 4

mvt:
    # Save callee-saved registers we'll use
    push    r12
    push    r13
    push    r14
    push    r15
    push    rbx

    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    mov     r12, rdi      # r12 = n
    mov     r13, rsi      # r13 = x1
    mov     r14, rdx      # r14 = x2
    mov     r15, rcx      # r15 = y_1
    # r8 = y_2, r9 = A

    mov     r10, r12      # r10 = n (copy for loop)
    test    r10, r10
    jle     .Ldone

    xor     r11, r11      # r11 = i = 0

.Lrow_loop:
    cmp     r11, r10
    jge     .Ldone

    # Compute pointer to row i of A: A + i*n*8
    mov     rbx, r10
    mul     rbx, r11      # rbx = n * i
    shl     rbx, 3        # rbx = n * i * 8
    lea     rbx, [r9 + rbx]   # rbx = &A[i*n]

    # Load y_2[i] and broadcast to ymm0
    lea     rax, [r8 + r11*8]
    vbroadcastsd ymm0, [rax]

    # Initialize dot product accumulator ymm1 to zero
    vxorps  ymm1, ymm1, ymm1

    # Scalar accumulator for tail (xmm4)
    vxorps  xmm4, xmm4, xmm4

    # Vector part: process 4 doubles at a time
    mov     r12, r10
    and     r12, -4       # r12 = n & ~3

    xor     r13, r13      # r13 = j = 0

.Lvec_inner:
    cmp     r13, r12
    jge     .Lscalar_tail

    # Load A[i][j..j+3]
    lea     rax, [rbx + r13*8]
    vmovupd ymm2, [rax]

    # Load y_1[j..j+3]
    lea     rax, [r15 + r13*8]
    vmovupd ymm3, [rax]

    # dot += A[i][j..j+3] * y_1[j..j+3]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm1, ymm1, ymm2

    # Reload A[i][j..j+3]
    lea     rax, [rbx + r13*8]
    vmovupd ymm2, [rax]

    # x2[j..j+3] += A[i][j..j+3] * y_2[i]
    vmulpd  ymm2, ymm2, ymm0

    lea     rax, [r14 + r13*8]
    vmovupd ymm3, [rax]
    vaddpd  ymm3, ymm3, ymm2
    vmovupd [rax], ymm3

    add     r13, 4
    jmp     .Lvec_inner

.Lscalar_tail:
    # Process remaining elements j from r13 to n-1
.Lscalar_loop:
    cmp     r13, r10
    jge     .Lrow_end

    # Load A[i][j]
    lea     rax, [rbx + r13*8]
    movsd   xmm2, [rax]

    # Load y_1[j]
    lea     rax, [r15 + r13*8]
    movsd   xmm3, [rax]

    # dot_scalar += A[i][j] * y_1[j]
    vmulpd  xmm2, xmm2, xmm3
    vaddpd  xmm4, xmm4, xmm2

    # Load A[j*n + i] for x2 update
    mov     rax, r10
    imul    rax, r13      # rax = n * j
    add     rax, r11      # rax = n * j + i
    shl     rax, 3        # rax = (n*j + i) * 8
    lea     rax, [r9 + rax]
    movsd   xmm3, [rax]

    # x2[j] += A[j*n + i] * y_2[i]
    vmulpd  xmm3, xmm3, xmm0

    lea     rax, [r14 + r13*8]
    movsd   xmm2, [rax]
    vaddpd  xmm2, xmm2, xmm3
    movsd   [rax], xmm2

    add     r13, 1
    jmp     .Lscalar_loop

.Lrow_end:
    # Reduce ymm1 to scalar
    # ymm1 = [s0, s1, s2, s3]
    vextracti128 xmm5, ymm1, 1   # xmm5 = [s2, s3]
    vaddpd  xmm5, xmm5, ymm1     # xmm5 = [s0+s2, s1+s3]

    # Add the two halves of xmm5
    movdqa  xmm6, xmm5
    psrldq  xmm6, 8               # xmm6 = [s1+s3, 0, 0, 0]
    vaddpd  xmm5, xmm5, xmm6      # xmm5 = [s0+s1+s2+s3, ...]

    # Add scalar tail accumulator
    # xmm4 has the scalar sum, need to add to lane 0
    # Move xmm4 to xmm6 and extract lane 0
    movdqa  xmm6, xmm4
    # Actually, let's just add the full xmm4 to lane 0 by adding to lower 64 bits
    # Better approach: extract low 64 bits of xmm4
    vextractf128 xmm6, ymm1, 0    # this gives back low 128 bits of ymm1, not useful
    # Let me redo: add xmm4 to the result properly
    # The scalar accumulator xmm4 has value in lane 0 only (upper lanes are 0 or garbage)
    # Actually vaddpd on xmm4 with itself would double it. Let's be careful.
    # The scalar loop accumulated into xmm4 using vaddpd, so only lane 0 is meaningful.
    # Let's just add xmm4 to xmm5
    vaddpd  xmm5, xmm5, xmm4

    # x1[i] += sum
    lea     rax, [r13 + r11*8]
    movsd   xmm6, [rax]
    vaddpd  xmm6, xmm6, xmm5
    movsd   [rax], xmm6

    add     r11, 1
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     rbx
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    ret
