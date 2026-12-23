.globl mm3
.text

# void mm3(long ni, long nj, long nk, long nl, long nm,
#           double *E, const double *A, const double *B,
#           double *F, const double *C, const double *D, double *G)
#
# Computes G = (A*B) * (C*D)
#   A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl
#   E: ni x nj (scratch = A*B), F: nj x nl (scratch = C*D), G: ni x nl (output)

mm3:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 200

    # Save register args (rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E)
    mov [rsp+48],  rdi          # ni
    mov [rsp+56],  rsi          # nj
    mov [rsp+64],  rdx          # nk
    mov [rsp+72],  rcx          # nl
    mov [rsp+80],  r8           # nm
    mov [rsp+88],  r9           # E

    # Save stack args (orig_rsp = rsp + 248)
    mov [rsp+96],  [rsp+256]   # A
    mov [rsp+104], [rsp+264]   # B
    mov [rsp+112], [rsp+272]   # F
    mov [rsp+120], [rsp+280]   # C
    mov [rsp+128], [rsp+288]   # D
    mov [rsp+136], [rsp+296]   # G

    # === Matmul 1: E = A * B (m=ni, n=nj, k=nk) ===
    mov [rsp+0],  [rsp+48]     # m = ni
    mov [rsp+8],  [rsp+56]     # n = nj
    mov [rsp+16], [rsp+64]     # k = nk
    mov [rsp+24], [rsp+96]     # A
    mov [rsp+32], [rsp+104]    # B
    mov [rsp+40], [rsp+88]     # E (output)
    call do_matmul

    # === Matmul 2: F = C * D (m=nj, n=nl, k=nm) ===
    mov [rsp+0],  [rsp+56]     # m = nj
    mov [rsp+8],  [rsp+72]     # n = nl
    mov [rsp+16], [rsp+80]     # k = nm
    mov [rsp+24], [rsp+120]    # C
    mov [rsp+32], [rsp+128]    # D
    mov [rsp+40], [rsp+112]    # F (output)
    call do_matmul

    # === Matmul 3: G = E * F (m=ni, n=nl, k=nj) ===
    mov [rsp+0],  [rsp+48]     # m = ni
    mov [rsp+8],  [rsp+72]     # n = nl
    mov [rsp+16], [rsp+56]     # k = nj
    mov [rsp+24], [rsp+88]     # E
    mov [rsp+32], [rsp+112]    # F
    mov [rsp+40], [rsp+136]    # G (output)
    call do_matmul

    # Epilogue
    add rsp, 200
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

# ---------------------------------------------------------------------------
# do_matmul: computes C = A * B
#   Params on stack at entry: [rsp+8]=m, [rsp+16]=n, [rsp+24]=k,
#                             [rsp+32]=A, [rsp+40]=B, [rsp+48]=C
#   A is m x k, B is k x n, C is m x n (row-major)
# ---------------------------------------------------------------------------
do_matmul:
    push rdi
    push rsi
    push rdx
    push rcx
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15

    # After 12 pushes (96 bytes):
    #   [rsp+104] = m
    #   [rsp+112] = n
    #   [rsp+120] = k
    #   [rsp+128] = A
    #   [rsp+136] = B
    #   [rsp+144] = C
    mov r12, [rsp+104]    # m
    mov r13, [rsp+112]    # n
    mov r14, [rsp+120]    # k
    mov r15, [rsp+128]    # A base
    mov rbx, [rsp+136]    # B base
    mov rsi, [rsp+144]    # C base (output)

    # Precompute B column stride (n*8 bytes)
    mov r8, r13
    shl r8, 3

    # i loop: i = m-1 down to 0
    mov rdi, r12
    dec rdi
.Li_loop:
    # A_row_base = A + i*k*8
    mov r9, rdi
    imul r14, r9           # r9 = i * k
    shl r9, 3
    add r9, r15            # r9 = &A[i][0]

    # j loop: j = n-1 down to 0
    mov rdx, r13
    dec rdx
.Lj_loop:
    # ptr_B = B + j*n*8  (start at B[0][j], step by n*8)
    mov rcx, rdx
    imul r13, rcx          # rcx = j * n
    shl rcx, 3
    add rcx, rbx           # rcx = &B[0][j]

    # Inner dot-product loop over p = 0..k-1
    mov r10, r14           # p counter
    xorps xmm0, xmm0       # sum = 0.0

.Linner:
    movsd xmm1, [rcx]      # xmm1 = B[p][j]
    mulsd xmm1, [r9]       # xmm1 = B[p][j] * A[i][p]
    addsd xmm0, xmm1       # sum += A[i][p] * B[p][j]
    add r9, 8              # ptr_A += 8
    add rcx, r8            # ptr_B += n*8
    dec r10
    jnz .Linner

    # Store C[i][j] = sum
    # C[i][j] at C_base + i*n*8 + j*8
    mov r11, rdi
    imul r13, r11          # r11 = i * n
    shl r11, 3
    add r11, rsi           # r11 = &C[i][0]
    lea r11, [r11 + rdx*8] # r11 = &C[i][j]
    movsd [r11], xmm0

    # Decrement j; exit if negative
    dec rdx
    jns .Lj_loop

    # Decrement i; exit if negative
    dec rdi
    jns .Li_loop

    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rcx
    pop rdx
    pop rsi
    pop rdi
    ret
