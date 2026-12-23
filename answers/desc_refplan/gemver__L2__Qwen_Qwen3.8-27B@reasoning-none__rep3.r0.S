.text
.globl gemver

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)

gemver:
    push    rbp
    mov     rbp, rsp
    sub     rsp, 120
    # Stack: [rbp-8] to [rbp-120] for locals
    # Save params:
    movsd   [rbp-8],  xmm0      # alpha
    movsd   [rbp-16], xmm1      # beta
    mov     [rbp-24], rdi       # n
    mov     [rbp-32], rsi       # A
    mov     [rbp-40], rdx       # u1
    mov     [rbp-48], rcx       # v1
    mov     [rbp-56], r8        # u2
    mov     [rbp-64], r9        # v2
    mov     [rbp-72], [rsp+8+8] # w
    mov     [rbp-80], [rsp+8+16] # x
    mov     [rbp-88], [rsp+8+24] # y
    mov     [rbp-96], [rsp+8+32] # z
    
    # Load regs:
    mov     r15, [rbp-24]       # n
    mov     r13, [rbp-32]       # A
    mov     r14, [rbp-40]       # u1
    mov     rcx, [rbp-48]       # v1
    mov     r8,  [rbp-56]       # u2
    mov     r9,  [rbp-64]       # v2
    mov     r10, [rbp-72]       # w
    mov     r11, [rbp-80]       # x
    mov     rbx, [rbp-88]       # y
    mov     r12, [rbp-96]       # z
    
    # nvec
    mov     rax, r15
    and     rax, -4
    mov     [rbp-104], rax      # nvec
    
    # STEP 1: A += u1 v1^T + u2 v2^T
    xor     rsi, rsi
    mov     rdx, [rbp-104]
    
.s1_outer:
    cmp     rsi, r15
    jae     .s1_done
    mov     rax, rsi
    shl     rax, 3
    movsd   xmm4, [r14 + rax]
    movsd   xmm5, [r8 + rax]
    mov     rax, r15
    imul    rax, rsi
    shl     rax, 3
    lea     rax, [r13 + rax]
    xor     rdi, rdi
.s1_vec:
    cmp     rdi, rdx
    jae     .s1_scal
    movupd  ymm0, [rcx + rdi*8]
    movupd  ymm1, [r9 + rdi*8]
    movupd  ymm2, [rax + rdi*8]
    vbroadcastsd ymm3, xmm4
    vmulpd  ymm3, ymm3, ymm0
    vbroadcastsd ymm4, xmm5
    vmulpd  ymm4, ymm4, ymm1
    vaddpd  ymm3, ymm3, ymm4
    vaddpd  ymm2, ymm2, ymm3
    movupd  [rax + rdi*8], ymm2
    add     rdi, 4
    jmp     .s1_vec
.s1_scal:
    mov     rdi, rdx
.s1_scal_l:
    cmp     rdi, r15
    jae     .s1_next
    movsd   xmm0, [rcx + rdi*8]
    vmulsd  xmm0, xmm4, xmm0
    movsd   xmm1, [r9 + rdi*8]
    vmulsd  xmm1, xmm5, xmm1
    vaddsd  xmm0, xmm0, xmm1
    movsd   xmm2, [rax + rdi*8]
    vaddsd  xmm2, xmm2, xmm0
    movsd   [rax + rdi*8], xmm2
    add     rdi, 1
    jmp     .s1_scal_l
.s1_next:
    add     rsi, 1
    jmp     .s1_outer
.s1_done:
    
    # STEP 2: x += beta * A^T y
    # For each row r: x[c] += beta * y[r] * A[r][c]
    xor     rsi, rsi
.s2_outer:
    cmp     rsi, r15
    jae     .s2_done
    # y[rsi]
    movsd   xmm4, [rbx + rsi*8]
    # beta * y[rsi]
    movsd   xmm5, [rbp-16]      # beta
    vmulsd  xmm5, xmm5, xmm4    # xmm5 = beta * y[rsi]
    # A row
    mov     rax, r15
    imul    rax, rsi
    shl     rax, 3
    lea     rax, [r13 + rax]
    # For each col c: x[c] += xmm5 * A[rsi][c]
    xor     rdi, rdi
.s2_vec:
    cmp     rdi, [rbp-104]
    jae     .s2_scal
    vbroadcastsd ymm0, xmm5
    movupd  ymm1, [rax + rdi*8]
    vmulpd  ymm0, ymm0, ymm1
    movupd  ymm2, [r11 + rdi*8]
    vaddpd  ymm2, ymm2, ymm0
    movupd  [r11 + rdi*8], ymm2
    add     rdi, 4
    jmp     .s2_vec
.s2_scal:
    mov     rdi, [rbp-104]
.s2_scal_l:
    cmp     rdi, r15
    jae     .s2_next
    movsd   xmm0, [rax + rdi*8]
    vmulsd  xmm0, xmm5, xmm0
    movsd   xmm1, [r11 + rdi*8]
    vaddsd  xmm1, xmm1, xmm0
    movsd   [r11 + rdi*8], xmm1
    add     rdi, 1
    jmp     .s2_scal_l
.s2_next:
    add     rsi, 1
    jmp     .s2_outer
.s2_done:
    
    # STEP 3: x += z
    xor     rdi, rdi
.s3_vec:
    cmp     rdi, [rbp-104]
    jae     .s3_scal
    movupd  ymm0, [r11 + rdi*8]
    movupd  ymm1, [r12 + rdi*8]
    vaddpd  ymm0, ymm0, ymm1
    movupd  [r11 + rdi*8], ymm0
    add     rdi, 4
    jmp     .s3_vec
.s3_scal:
    mov     rdi, [rbp-104]
.s3_scal_l:
    cmp     rdi, r15
    jae     .s3_done
    movsd   xmm0, [r11 + rdi*8]
    movsd   xmm1, [r12 + rdi*8]
    vaddsd  xmm0, xmm0, xmm1
    movsd   [r11 + rdi*8], xmm0
    add     rdi, 1
    jmp     .s3_scal_l
.s3_done:
    
    # STEP 4: w += alpha * A x
    xor     rsi, rsi
.s4_outer:
    cmp     rsi, r15
    jae     .s4_done
    # A row
    mov     rax, r15
    imul    rax, rsi
    shl     rax, 3
    lea     rax, [r13 + rax]
    # Dot product of A row and x
    xorpd   xmm0, xmm0
    xor     rdi, rdi
.s4_vec:
    cmp     rdi, [rbp-104]
    jae     .s4_scal
    movupd  ymm1, [rax + rdi*8]
    movupd  ymm2, [r11 + rdi*8]
    vmulpd  ymm1, ymm1, ymm2
    # Horizontal add: sum 4 lanes
    movupd  ymm3, ymm1
    psrlq   ymm3, 128
    vaddpd  ymm1, ymm1, ymm3
    movupd  ymm3, ymm1
    psrldq  ymm3, 8
    vaddpd  ymm1, ymm1, ymm3
    movupd  ymm3, ymm1
    psrldq  ymm3, 4
    vaddpd  ymm1, ymm1, ymm3
    vextractf128 xmm3, ymm1, 0
    vextractf128 xmm4, ymm1, 1
    vaddpd  xmm3, xmm3, xmm4
    vaddpd  xmm0, xmm0, xmm3
    add     rdi, 4
    jmp     .s4_vec
.s4_scal:
    mov     rdi, [rbp-104]
.s4_scal_l:
    cmp     rdi, r15
    jae     .s4_next
    movsd   xmm1, [rax + rdi*8]
    movsd   xmm2, [r11 + rdi*8]
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    add     rdi, 1
    jmp     .s4_scal_l
.s4_next:
    # w[rsi] += alpha * dot
    movsd   xmm1, [rbp-8]       # alpha
    vmulsd  xmm1, xmm1, xmm0    # alpha * dot
    movsd   xmm2, [r10 + rsi*8] # w[rsi]
    vaddsd  xmm2, xmm2, xmm1
    movsd   [r10 + rsi*8], xmm2
    add     rsi, 1
    jmp     .s4_outer
.s4_done:
    
    vzeroupper
    leave
    ret
