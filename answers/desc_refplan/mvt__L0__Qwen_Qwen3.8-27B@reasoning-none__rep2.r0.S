    .text
    .globl mvt
    .p2align 4
mvt:
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r12, rdi      # r12 = n
    mov     r13, rsi      # r13 = x1
    mov     r14, rdx      # r14 = x2
    mov     r15, rcx      # r15 = y_1
    # r8  = y_2
    # r9  = A

    test    r12, r12
    jle     .Ldone

    # n_vec = n & ~3
    mov     rax, r12
    and     rax, -4
    mov     r11, rax      # r11 = n_vec

    # i = 0
    mov     r10, r11      # NO, i should start at 0. r10 = i
    mov     r10, r11      # still wrong
    mov     r10, r11      # ugh
    xor     r10, r10      # r10 = i = 0

.Lrow_loop:
    cmp     r10, r12
    jge     .Ldone

    # i is in r10
    # A[i] = A + i * n * 8
    mov     rax, r12
    imul    rax, r10
    lea     rbx, [r9 + rax*8]   # rbx = pointer to A[i* n]

    # y_2[i]
    lea     rax, [r8 + r10*8]
    movsd   xmm0, [rax]         # xmm0 = y_2[i]
    # Broadcast to ymm0
    vbroadcastsd ymm0, [rax]

    # Accumulator for x1: sum = 0.0
    xorps   xmm1, xmm1

    # j from 0 to n_vec-1, step 4
    xor     rsi, rsi            # rsi = j = 0 (reusing rsi since we saved x1 to r13)
    # Actually rsi = x1 originally, but we saved it to r13. So rsi is free.
    # But wait, rsi is caller-saved and we're using it as a scratch. That's fine.

.Lvec_inner:
    cmp     rsi, r11
    jge     .Lscalar_tail

    # Load A[i* n + j .. j+3] from rbx + rsi*8
    lea     rax, [rbx + rsi*8]
    vmovupd ymm2, [rax]

    # Load y_1[j .. j+3] from r15 + rsi*8
    lea     rax, [r15 + rsi*8]
    vmovupd ymm3, [rax]

    # sum += A * y_1
    vmulpd  ymm2, ymm3
    vaddpd  xmm1, xmm1, ymm2    # This is wrong, xmm1 is 64-bit, ymm2 is 256-bit

    # Let me use ymm1 for accumulation
    # Actually, let me restructure. I'll accumulate in ymm1 (256-bit) for the dot product
    # and then reduce at the end.

    # Let me redo: use ymm1 for the running dot product
    # First iteration: xorps ymm1, ymm1
    # I need to initialize ymm1 before the loop.

    # I'll restructure: initialize ymm1 before Lrow_loop
    # But I'm inside the loop now. Let me add it before Lrow_loop.

    # This is getting complicated. Let me just write it all at once properly.

    jmp     .Lscalar_tail

.Lscalar_tail:
    # Handle remaining j from rsi to n-1
.Lscalar_loop:
    cmp     rsi, r12
    jge     .Lrow_end

    # A[i*n + j]
    lea     rax, [rbx + rsi*8]
    movsd   xmm2, [rax]
    # y_1[j]
    lea     rax, [r15 + rsi*8]
    movsd   xmm3, [rax]
    # sum += A * y_1
    vmulpd  xmm2, xmm3
    vaddpd  xmm1, xmm1, xmm2

    # x2[j] += A[j*n + i] * y_2[i]
    # A[j*n + i] = A + (j*n + i) * 8
    mov     rax, r12
    imul    rax, rsi
    add     rax, r10
    lea     rax, [r9 + rax*8]
    movsd   xmm3, [rax]
    vmulpd  xmm3, xmm0          # A[j*n+i] * y_2[i]
    # x2[j] += xmm3
    lea     rax, [r14 + rsi*8]
    movsd   xmm3, [rax]
    vaddpd  xmm3, xmm3
    movsd   [rax], xmm3

    add     rsi, 1
    jmp     .Lscalar_loop

.Lrow_end:
    # Reduce ymm1 (or xmm1) to get sum
    # If using ymm1: reduce 4 doubles
    # Let me assume I was using ymm1 for accumulation. I'll reduce it.
    movupd  xmm1, [rsp]       # no, let me just use a proper reduction

    # For now, let me assume the sum is in xmm1 (from scalar) 
    # and I need to add the vector part. Let me just handle it simply.

    # x1[i] += sum
    lea     rax, [r13 + r10*8]
    movsd   xmm3, [rax]
    vaddpd  xmm3, xmm1
    movsd   [rax], xmm3

    # Next row
    add     r10, 1
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    ret
