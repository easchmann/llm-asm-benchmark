    .text
    .globl mvt
    .p2align 4
mvt:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    mov     r12, rdi      # r12 = n
    mov     r13, rsi      # r13 = x1
    mov     r14, rdx      # r14 = x2
    mov     r15, rcx      # r15 = y_1
    # r8 = y_2, r9 = A

    test    r12d, r12d
    jle     .Ldone

    xor     rdx, rdx      # rdx = i = 0

.Lrow_loop:
    cmp     rdx, r12
    jge     .Ldone

    # rbx = &A[i*n]
    mov     rax, r12
    imul    rax, rdx
    shl     rax, 3
    lea     rbx, [r9 + rax]

    # ymm0 = broadcast of y_2[i]
    lea     rax, [rdx*8]
    lea     rax, [r8 + rax]
    vbroadcastsd ymm0, [rax]

    # ymm1 = dot product accumulator, zeroed
    vxorps  ymm1, ymm1, ymm1

    # Vector part: j from 0, step 4, while j+4 <= n
    mov     rcx, r12
    and     rcx, -4       # rcx = n & ~3 (number of elements in vector part)
    xor     rsi, rsi      # rsi = j

.Lvec_inner:
    cmp     rsi, rcx
    jge     .Lscalar_tail

    # Load A[i*n + j .. j+3]
    lea     rax, [rbx + rsi*8]
    vmovupd ymm2, [rax]

    # Load y_1[j .. j+3]
    lea     rax, [r15 + rsi*8]
    vmovupd ymm3, [rax]

    # dot += A_row[j..j+3] * y_1[j..j+3]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm1, ymm1, ymm2

    # x2[j..j+3] += A[i][j..j+3] * y_2[i]
    # Reload A since ymm2 was overwritten
    lea     rax, [rbx + rsi*8]
    vmovupd ymm2, [rax]
    vmulpd  ymm2, ymm2, ymm0

    lea     rax, [r14 + rsi*8]
    vmovupd ymm3, [rax]
    vaddpd  ymm3, ymm3, ymm2
    vmovupd [rax], ymm3

    add     rsi, 4
    jmp     .Lvec_inner

.Lscalar_tail:
    # rsi = n & ~3, process j from rsi to n-1
.Lscalar_loop:
    cmp     rsi, r12
    jge     .Lrow_end

    # j = rsi
    # A[i][j] for dot product
    lea     rax, [rbx + rsi*8]
    movsd   xmm2, [rax]

    # y_1[j]
    lea     rax, [r15 + rsi*8]
    movsd   xmm3, [rax]

    # dot += A[i][j] * y_1[j]
    vmulpd  xmm2, xmm2, xmm3

    # We need to add this to ymm1. Let's add to the appropriate lane.
    # Since we're in scalar tail, let's accumulate separately and add at end.
    # Use xmm4 as scalar accumulator
    vaddpd  xmm4, xmm4, xmm2

    # x2[j] += A[j*n + i] * y_2[i]
    mov     rax, r12
    imul    rax, rsi
    add     rax, rdx
    shl     rax, 3
    lea     rax, [r9 + rax]
    movsd   xmm3, [rax]

    vmulpd  xmm3, xmm3, xmm0

    lea     rax, [r14 + rsi*8]
    movsd   xmm3, [rax]
    vaddpd  xmm3, xmm3, xmm3
    movsd   [rax], xmm3

    add     rsi, 1
    jmp     .Lscalar_loop

.Lrow_end:
    # Reduce ymm1 to scalar sum
    # ymm1 has [lane0, lane1, lane2, lane3]
    vextracti128 xmm5, ymm1, 1   # xmm5 = [lane3, lane2]
    vaddpd  xmm5, xmm5, ymm1     # xmm5 = [lane0+lane2, lane1+lane3]
    # Now sum the two halves of xmm5
    mov     [rsp-16], xmm5
    movsd   xmm5, [rsp-8]
    movsd   xmm6, [rsp-16]
    vaddpd  xmm5, xmm5, xmm6

    # Add scalar accumulator
    vaddpd  xmm5, xmm5, xmm4

    # x1[i] += sum
    lea     rax, [r13 + rdx*8]
    movsd   xmm6, [rax]
    vaddpd  xmm6, xmm6, xmm5
    movsd   [rax], xmm6

    add     rdx, 1
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
