# heat3d - 3D heat equation stencil kernel
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# AT&T syntax, x86-64 System V, GNU assembler.
# Uses AVX (256-bit) for the inner k-loop, SSE2 scalars for the remainder.
#
# For each timestep:
#   B[i][j][k] = 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
#              + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
#              + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
#              + A[i][j][k]
#   then the same with the roles of A and B swapped.
# Boundary elements are never written.

    .section .rodata
    .p2align 3
.LC125:
    .quad 0x3fc0000000000000        # double 0.125

    .text
    .p2align 4
    .globl heat3d
    .type heat3d, @function
heat3d:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 8

    mov     rbx, rdi                # tsteps counter
    mov     r12, rsi                # n
    mov     r14, rdx                # A
    mov     r15, rcx                # B

.Lt_loop:
    test    rbx, rbx
    jz      .Ldone

    mov     rdi, r14                # src = A
    mov     rsi, r15                # dst = B
    mov     rdx, r12                # n
    call    .Lapply                 # B = stencil(A)

    mov     rdi, r15                # src = B
    mov     rsi, r14                # dst = A
    mov     rdx, r12                # n
    call    .Lapply                 # A = stencil(B)

    dec     rbx
    jmp     .Lt_loop

.Ldone:
    vzeroupper
    add     rsp, 8
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

# ------------------------------------------------------------------------
# Local stencil application:
#   dst(i,j,k) = 0.125*(src(i+1,j,k) - 2*src(i,j,k) + src(i-1,j,k))
#              + 0.125*(src(i,j+1,k) - 2*src(i,j,k) + src(i,j-1,k))
#              + 0.125*(src(i,j,k+1) - 2*src(i,j,k) + src(i,j,k-1))
#              + src(i,j,k)
# for 1 <= i,j,k <= n-2. Boundaries of dst untouched.
#
# Entry: rdi = src, rsi = dst, rdx = n
# Preserves rbx, rbp, r12-r15 (heat3d's state); clobbers the rest.
# ------------------------------------------------------------------------
    .p2align 4
.Lapply:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    vbroadcastsd ymm14, [rip + .LC125]     # 0.125 constant (AVX)
    movsd   xmm5, [rip + .LC125]           # 0.125 constant (scalar)

    # Strides and trip counts
    mov     r9, rdx
    shl     r9, 3                   # r9 = s1 = n*8         (j stride, bytes)
    mov     r8, rdx
    imul    r8, rdx
    shl     r8, 3                   # r8 = s2 = n*n*8       (i stride, bytes)
    lea     r10, [rdx - 2]          # r10 = m = n-2         (interior count)
    mov     rdx, r9
    imul    rdx, r10                # m * s1
    neg     rdx
    add     rdx, r8                 # rdx = delta = s2 - m*s1 (= 16n > 0)

    # rbx = p : src pointer to element (i=1, j=1, k=1)
    lea     rbx, [rdi + r8]
    add     rbx, r9
    add     rbx, 8
    # rbp = q : dst pointer to element (i=1, j=1, k=1)
    lea     rbp, [rsi + r8]
    add     rbp, r9
    add     rbp, 8

    mov     rcx, r10                # i loop counter
    test    rcx, rcx
    jz      .Lapply_done

.Li_loop:
    mov     rsi, r10                # scalar remainder = m & 3
    and     rsi, 3
    mov     rdi, r10                # j loop counter

.Lj_loop:
    # Materialize row pointers for the current (i, j):
    lea     r12, [rbx + r8]         # r12 = p + s2   (i+1 row)
    mov     r13, rbx
    sub     r13, r8                 # r13 = p - s2   (i-1 row)
    lea     r14, [rbx + r9]         # r14 = p + s1   (j+1 row)
    mov     r15, rbx
    sub     r15, r9                 # r15 = p - s1   (j-1 row)

    mov     r11, r10
    shr     r11, 2                  # r11 = number of 4-wide vector chunks
    xor     rax, rax                # rax = byte offset of k into the row
    test    r11, r11
    jz      .Lk_scalar

.Lk_vec:
    vmovupd ymm0, [rbx + rax]               # c     = A(i,j,k..k+3)
    vaddpd  ymm1, ymm0, ymm0                # 2c
    # --- i direction term ---
    vmovupd ymm2, [r12 + rax]               # A(i+1,j,k)
    vsubpd  ymm2, ymm2, ymm1                # - 2c
    vaddpd  ymm2, ymm2, [r13 + rax]         # + A(i-1,j,k)
    vmulpd  ymm2, ymm2, ymm14               # * 0.125
    # --- j direction term ---
    vmovupd ymm3, [r14 + rax]               # A(i,j+1,k)
    vsubpd  ymm3, ymm3, ymm1
    vaddpd  ymm3, ymm3, [r15 + rax]         # + A(i,j-1,k)
    vmulpd  ymm3, ymm3, ymm14
    vaddpd  ymm2, ymm2, ymm3                # t1 + t2
    # --- k direction term ---
    vmovupd ymm3, [rbx + rax + 8]           # A(i,j,k+1)
    vsubpd  ymm3, ymm3, ymm1
    vaddpd  ymm3, ymm3, [rbx + rax - 8]     # + A(i,j,k-1)
    vmulpd  ymm3, ymm3, ymm14
    vaddpd  ymm2, ymm2, ymm3                # + t3
    vaddpd  ymm2, ymm2, ymm0                # + c
    vmovupd [rbp + rax], ymm2               # B(i,j,k..k+3) = result
    add     rax, 32
    dec     r11
    jnz     .Lk_vec

.Lk_scalar:
    mov     r11, rsi
    test    r11, r11
    jz      .Lk_end

.Lk_scal:
    movsd   xmm0, [rbx + rax]               # c
    movsd   xmm1, xmm0
    addsd   xmm1, xmm0                      # 2c
    movsd   xmm2, [r12 + rax]               # A(i+1,j,k)
    subsd   xmm2, xmm1
    addsd   xmm2, [r13 + rax]
    mulsd   xmm2, xmm5
    movsd   xmm3, [r14 + rax]
    subsd   xmm3, xmm1
    addsd   xmm3, [r15 + rax]
    mulsd   xmm3, xmm5
    addsd   xmm2, xmm3
    movsd   xmm3, [rbx + rax + 8]
    subsd   xmm3, xmm1
    addsd   xmm3, [rbx + rax - 8]
    mulsd   xmm3, xmm5
    addsd   xmm2, xmm3
    addsd   xmm2, xmm0
    movsd   [rbp + rax], xmm2
    add     rax, 8
    dec     r11
    jnz     .Lk_scal

.Lk_end:
    add     rbx, r9                 # p += s1   (next j)
    add     rbp, r9                 # q += s1
    dec     rdi
    jnz     .Lj_loop

    add     rbx, rdx                # p += delta  (next i, back to j=1)
    add     rbp, rdx                # q += delta
    dec     rcx
    jnz     .Li_loop

.Lapply_done:
    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size heat3d, .-heat3d
