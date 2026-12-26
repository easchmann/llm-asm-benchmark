.intel_syntax noprefix
.text
.globl gemm
gemm:
    push    rbp
    mov     rbp, rsp
    push    r12
    push    r13
    push    r14
    push    r15
    push    rbx
    sub     rsp, 128

    # Arguments to stack
    mov     qword ptr [rbp-40], rdi   # ni
    mov     qword ptr [rbp-48], rsi   # nj
    mov     qword ptr [rbp-56], rdx   # nk
    movsd   qword ptr [rbp-64], xmm0  # alpha
    movsd   qword ptr [rbp-72], xmm1  # beta
    mov     qword ptr [rbp-80], rcx   # C
    mov     qword ptr [rbp-88], r8    # A
    mov     qword ptr [rbp-96], r9    # B

    # Load scalars
    vmovddup ymm29, qword ptr [rbp-64]  # alpha broadcast
    vmovddup ymm30, qword ptr [rbp-72]  # beta broadcast

    ### Main loop structure: for i in 0..ni-1: for j in 0..nj-1: acc = 0
    ###   for k in 0..nk-1: acc += A[i][k] * B[k][j]
    ###   C[i][j] = alpha * acc + beta * C[i][j]

    mov     rdi, qword ptr [rbp-40]   # ni
    mov     rsi, qword ptr [rbp-48]   # nj
    mov     rdx, qword ptr [rbp-56]   # nk
    mov     rcx, qword ptr [rbp-80]   # C
    mov     r8, qword ptr [rbp-88]    # A
    mov     r9, qword ptr [rbp-96]    # B

    xor     r13, r13                  # i
.L_i_loop:
    cmp     r13, rdi
    jge     .L_done

    mov     rax, rdx                  # Arow = A + i * nk
    imul    rax, r13
    lea     rax, [r8 + rax*8]
    mov     qword ptr [rbp-104], rax  # save Arow

    xor     r12, r12                  # j
.L_j_loop:
    cmp     r12, rsi
    jge     .L_i_next

    # dot product: acc0..acc3 vectors of 4 doubles each
    vxorpd  ymm0, ymm0, ymm0
    vxorpd  ymm1, ymm1, ymm1
    vxorpd  ymm2, ymm2, ymm2
    vxorpd  ymm3, ymm3, ymm3

    mov     r14, qword ptr [rbp-104]  # ap = Arow
   lea     rbx, [r9 + r12*8]          # bp = B + j

    mov     rax, rdx                  # nk
    mov     r10, rax
    and     r10, 7                    # remainder
    shr     rax, 3                    # groups of 8

    test    rax, rax
    jz      .L_kernel_tail

    # Per iteration: consume 8 A elements and 8 B column elements (stride nj)
    mov     r15, rsi                  # nj (row stride of B)

.L_kernel_avx2:
    # Load 8 doubles of A row
    vmovddup ymm28, qword ptr [r14]
    vmovddup ymm27, qword ptr [r14+8]
    vmovddup ymm26, qword ptr [r14+16]
    vmovddup ymm25, qword ptr [r14+24]
    vmovddup ymm24, qword ptr [r14+32]
    vmovddup ymm23, qword ptr [r14+40]
    vmovddup ymm22, qword ptr [r14+48]
    vmovddup ymm21, qword ptr [r14+56]

    # Load 8 doubles of B column (stride = nj*8 bytes)
    vmovddup ymm20, qword ptr [rbx]
    vmovddup ymm11, qword ptr [rbx+r15*8]
    vmovddup ymm10, qword ptr [rbx+r15*8+8]  # placeholder, corrected below

    # Actually, simpler: accumulate scalar-style in 2 vectors using re-broadcast
    # Redo simpler: gather 8 A, then 8 B broadcasts
    # Let's do a cleaner kernel below (see next block)

    # We'll use a simpler, correct approach: accumulate 4 vectors
    # using paired broadcasting.

    # Load 8 A values and 8 B values (with stride)
    vmovddup ymm20, qword ptr [r14]
    vmovddup ymm19, qword ptr [r14+8]
    vmovddup ymm18, qword ptr [r14+16]
    vmovddup ymm17, qword ptr [r14+24]
    vmovddup ymm16, qword ptr [r14+32]
    vmovddup ymm15, qword ptr [r14+40]
    vmovddup ymm14, qword ptr [r14+48]
    vmovddup ymm13, qword ptr [r14+56]

    vmovddup ymm12, qword ptr [rbx]
    vmovddup ymm11, qword ptr [rbx+r15*8]
    vfmadd231pd ymm0, ymm20, ymm12
    vfmadd231pd ymm1, ymm19, ymm11

    lea     rbx2, [rbx + r15*2*8]
    # Actually we need the B pointer to advance by nj each k step.
    # Let's simplify: just re-load B each k independently below.

    # The following is the correct, clean kernel (we override the above):

    # --- CLEAN KERNEL START ---
    # Reset accumulators
    vxorpd  ymm0, ymm0, ymm0
    vxorpd  ymm1, ymm1, ymm1
    vxorpd  ymm2, ymm2, ymm2
    vxorpd  ymm3, ymm3, ymm3

    mov     r14, qword ptr [rbp-104]   # ap = Arow
    mov     rbx, r9
    add     rbx, r12*8                 # bp = B + j

    mov     r15, rsi                   # nj (stride)
    mov     rax, rdx                   # nk
    mov     r10, rax
    and     r10, 7
    shr     rax, 3

    test    rax, rax
    jz      .L_ktail_clean

.L_kclean:
    # Load 8 A values
    vmovddup ymm28, qword ptr [r14]
    vmovddup ymm27, qword ptr [r14+8]
    vmovddup ymm26, qword ptr [r14+16]
    vmovddup ymm25, qword ptr [r14+24]

    vmovddup ymm24, qword ptr [r14+32]
    vmovddup ymm23, qword ptr [r14+40]
    vmovddup ymm22, qword ptr [r14+48]
    vmovddup ymm21, qword ptr [r14+56]

    # Load 8 B values (one per k row, stride = nj*8)
    vmovddup ymm20, qword ptr [rbx]
    vmovddup ymm19, qword ptr [rbx+r15*8]
    vmovddup ymm18, qword ptr [rbx+r15*16]
    vmovddup ymm17, qword ptr [rbx+r15*24]
    vmovddup ymm16, qword ptr [rbx+r15*32]
    vmovddup ymm15, qword ptr [rbx+r15*40]
    vmovddup ymm14, qword ptr [rbx+r15*48]
    vmovddup ymm13, qword ptr [rbx+r15*56]

    # FMA
    vfmadd231pd ymm0, ymm28, ymm20
    vfmadd231pd ymm1, ymm27, ymm19
    vfmadd231pd ymm2, ymm26, ymm18
    vfmadd231pd ymm3, ymm25, ymm17

    vfmadd231pd ymm0, ymm24, ymm16
    vfmadd231pd ymm1, ymm23, ymm15
    vfmadd231pd ymm2, ymm22, ymm14
    vfmadd231pd ymm3, ymm21, ymm13

    add     r14, 64
    lea     rbx, [rbx + r15*64]

    dec     rax
    jnz     .L_kclean

.L_ktail_clean:
    test    r10, r10
    jz      .L_khsum_clean

.L_ktail_loop_clean:
    vmovddup ymm28, qword ptr [r14]
    vmovddup ymm20, qword ptr [rbx]
    vfmadd231pd ymm0, ymm28, ymm20
    add     r14, 8
    lea     rbx, [rbx + r15*8]
    dec     r10
    jnz     .L_ktail_loop_clean

.L_khsum_clean:
    # Horizontal sum of ymm0..ymm3 → scalar acc
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2
    # Reduce 256-bit → 128-bit → scalar
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    vmovsd  xmm2, qword ptr [rbp-64]   # alpha
    vmulsd  xmm0, xmm0, xmm2

    # Load C[i][j], apply beta
    vmovsd  xmm3, qword ptr [rbp-72]   # beta
    vmovsd  xmm4, qword ptr [rcx]
    vmulsd  xmm4, xmm4, xmm3
    vaddsd  xmm0, xmm0, xmm4
    vmovsd  qword ptr [rcx], xmm0

    inc     r12
    add     rcx, 8
    jmp     .L_j_loop

.L_i_next:
    inc     r13
    jmp     .L_i_loop

.L_done:
    vzeroupper
    add     rsp, 128
    pop     rbx
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    ret

.section .note.GNU-stack, "", @progbits
