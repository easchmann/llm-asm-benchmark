.section .rodata
const_0_125:
    .quad 0x3fc0000000000000      # 0.125
const_0_25:
    .quad 0x3fd0000000000000      # 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    mov     %rsi, %r12            # r12 = n
    mov     %rdi, %r13            # r13 = tsteps
    mov     %rdx, %r14            # r14 = A (src base for first pass)
    mov     %rcx, %r15            # r15 = B (dst base for first pass)

    # Precompute n8 = n*8, n_sq8 = n*n*8
    mov     %r12, %rdi
    shl     $3, %rdi              # rdi = n8
    mov     %r12, %rbp
    imul    %r12, %rbp
    shl     $3, %rbp              # rbp = n_sq8

    # Allocate stack space for loop limits (32 bytes)
    sub     $32, %rsp
    # Store n-4, n-2, n-1
    mov     %r12, %rax
    sub     $4, %rax
    mov     %rax, (%rsp)          # [rsp]   = n_minus_4
    mov     %r12, %rax
    sub     $2, %rax
    mov     %rax, 8(%rsp)         # [rsp+8] = n_minus_2
    mov     %r12, %rax
    sub     $1, %rax
    mov     %rax, 16(%rsp)        # [rsp+16] = n_minus_1

    # Broadcast constants
    vpbroadcastsd const_0_125(%rip), %ymm7   # ymm7 = 0.125
    vpbroadcastsd const_0_25(%rip),  %ymm8   # ymm8 = 0.25

    # Main time-step loop
    test    %r13, %r13
    jz      .Lend_tsteps
.Ltsteps_loop:

    # ---------- First kernel: src = r14 (A), dst = r15 (B) ----------
    mov     %r15, %rsi
    sub     %r14, %rsi            # rsi = dst_minus_src = B - A

    # Initialize plane pointers for i=1
    mov     %r14, %r8             # plane_im1 = src_base
    mov     %r14, %r9
    add     %rbp, %r9             # plane_i = src_base + n_sq8
    mov     %r9, %r10
    add     %rbp, %r10            # plane_ip1 = src_base + 2*n_sq8

    mov     $1, %rcx              # i = 1
.Li_loop_1:
    mov     %rdi, %r11            # j_n8 = n8 (j=1)
    mov     $1, %rdx              # j = 1
.Lj_loop_1:
    # ----- Vectorized k loop (step 4) -----
    push    %rcx                  # save i counter
    mov     (%rsp), %rcx          # rcx = n_minus_4 (at rsp+8 after push)
    mov     $1, %rax              # k = 1
.Lk_loop_vec_1:
    lea     (%r9,%r11), %rbx      # rbx = center_base = plane_i + j_n8
    lea     (%rbx,%rsi), %rbp     # rbp = dst_row_base = center_base + dst_minus_src

    vmovupd (%rbx,%rax,8), %ymm0      # center k
    vmovupd -8(%rbx,%rax,8), %ymm1    # center k-1
    vmovupd 8(%rbx,%rax,8), %ymm2     # center k+1

    lea     (%r8,%r11), %rbx
    vmovupd (%rbx,%rax,8), %ymm3      # im1 k
    lea     (%r10,%r11), %rbx
    vmovupd (%rbx,%rax,8), %ymm4      # ip1 k
    lea     (%r9,%r11,%rdi,-1), %rbx  # plane_i + j_n8 - n8 (j-1)
    vmovupd (%rbx,%rax,8), %ymm5      # j-1 k
    lea     (%r9,%r11,%rdi,1), %rbx   # plane_i + j_n8 + n8 (j+1)
    vmovupd (%rbx,%rax,8), %ymm6      # j+1 k

    vmovapd %ymm3, %ymm9
    vaddpd  %ymm4, %ymm9
    vaddpd  %ymm5, %ymm9
    vaddpd  %ymm6, %ymm9
    vaddpd  %ymm1, %ymm9
    vaddpd  %ymm2, %ymm9              # ymm9 = sum of 6 neighbors

    vmulpd  %ymm7, %ymm9, %ymm9       # 0.125 * sum_neighbors
    vmulpd  %ymm8, %ymm0, %ymm0       # 0.25 * center
    vaddpd  %ymm9, %ymm0, %ymm0       # result

    vmovupd %ymm0, (%rbp,%rax,8)      # store to dst

    add     $4, %rax
    cmp     %rcx, %rax
    jle     .Lk_loop_vec_1

    pop     %rcx                      # restore i counter

    # ----- Scalar k loop (remainder) -----
    push    %rcx
    mov     8(%rsp), %rcx             # rcx = n_minus_2 (at rsp+16 after push)
.Lscalar_loop_1:
    lea     (%r9,%r11), %rbx
    lea     (%rbx,%rsi), %rbp

    vmovsd  (%rbx,%rax,8), %xmm0
    vmovsd  -8(%rbx,%rax,8), %xmm1
    vmovsd  8(%rbx,%rax,8), %xmm2

    lea     (%r8,%r11), %rbx
    vmovsd  (%rbx,%rax,8), %xmm3
    lea     (%r10,%r11), %rbx
    vmovsd  (%rbx,%rax,8), %xmm4
    lea     (%r9,%r11,%rdi,-1), %rbx
    vmovsd  (%rbx,%rax,8), %xmm5
    lea     (%r9,%r11,%rdi,1), %rbx
    vmovsd  (%rbx,%rax,8), %xmm6

    vaddsd  %xmm4, %xmm3
    vaddsd  %xmm5, %xmm3
    vaddsd  %xmm6, %xmm3
    vaddsd  %xmm1, %xmm3
    vaddsd  %xmm2, %xmm3              # xmm3 = sum_neighbors

    vmulsd  %xmm7, %xmm3, %xmm3       # 0.125 * sum
    vmulsd  %xmm8, %xmm0, %xmm0       # 0.25 * center
    vaddsd  %xmm3, %xmm0, %xmm0

    vmovsd  %xmm0, (%rbp,%rax,8)

    inc     %rax
    cmp     %rcx, %rax
    jle     .Lscalar_loop_1

    pop     %rcx

    # Next j
    add     $1, %rdx
    add     %rdi, %r11                # j_n8 += n8
    cmp     16(%rsp), %rdx            # compare with n_minus_1
    jle     .Lj_loop_1

    # Next i
    add     $1, %rcx
    mov     %r9, %r8                  # plane_im1 = plane_i
    mov     %r10, %r9                 # plane_i = plane_ip1
    add     %rbp, %r10                # plane_ip1 += n_sq8
    cmp     16(%rsp), %rcx
    jle     .Li_loop_1

    # ---------- Second kernel: src = r15 (B), dst = r14 (A) ----------
    # Swap src and dst
    mov     %r14, %rax
    mov     %r15, %r14
    mov     %rax, %r15

    mov     %r15, %rsi
    sub     %r14, %rsi                # rsi = dst_minus_src = A - B

    # Initialize plane pointers for i=1 (src is now r14)
    mov     %r14, %r8
    mov     %r14, %r9
    add     %rbp, %r9
    mov     %r9, %r10
    add     %rbp, %r10

    mov     $1, %rcx
.Li_loop_2:
    mov     %rdi, %r11
    mov     $1, %rdx
.Lj_loop_2:
    push    %rcx
    mov     (%rsp), %rcx
    mov     $1, %rax
.Lk_loop_vec_2:
    lea     (%r9,%r11), %rbx
    lea     (%rbx,%rsi), %rbp

    vmovupd (%rbx,%rax,8), %ymm0
    vmovupd -8(%rbx,%rax,8), %ymm1
    vmovupd 8(%rbx,%rax,8), %ymm2

    lea     (%r8,%r11), %rbx
    vmovupd (%rbx,%rax,8), %ymm3
    lea     (%r10,%r11), %rbx
    vmovupd (%rbx,%rax,8), %ymm4
    lea     (%r9,%r11,%rdi,-1), %rbx
    vmovupd (%rbx,%rax,8), %ymm5
    lea     (%r9,%r11,%rdi,1), %rbx
    vmovupd (%rbx,%rax,8), %ymm6

    vmovapd %ymm3, %ymm9
    vaddpd  %ymm4, %ymm9
    vaddpd  %ymm5, %ymm9
    vaddpd  %ymm6, %ymm9
    vaddpd  %ymm1, %ymm9
    vaddpd  %ymm2, %ymm9

    vmulpd  %ymm7, %ymm9, %ymm9
    vmulpd  %ymm8, %ymm0, %ymm0
    vaddpd  %ymm9, %ymm0, %ymm0

    vmovupd %ymm0, (%rbp,%rax,8)

    add     $4, %rax
    cmp     %rcx, %rax
    jle     .Lk_loop_vec_2

    pop     %rcx

    push    %rcx
    mov     8(%rsp), %rcx
.Lscalar_loop_2:
    lea     (%r9,%r11), %rbx
    lea     (%rbx,%rsi), %rbp

    vmovsd  (%rbx,%rax,8), %xmm0
    vmovsd  -8(%rbx,%rax,8), %xmm1
    vmovsd  8(%rbx,%rax,8), %xmm2

    lea     (%r8,%r11), %rbx
    vmovsd  (%rbx,%rax,8), %xmm3
    lea     (%r10,%r11), %rbx
    vmovsd  (%rbx,%rax,8), %xmm4
    lea     (%r9,%r11,%rdi,-1), %rbx
    vmovsd  (%rbx,%rax,8), %xmm5
    lea     (%r9,%r11,%rdi,1), %rbx
    vmovsd  (%rbx,%rax,8), %xmm6

    vaddsd  %xmm4, %xmm3
    vaddsd  %xmm5, %xmm3
    vaddsd  %xmm6, %xmm3
    vaddsd  %xmm1, %xmm3
    vaddsd  %xmm2, %xmm3

    vmulsd  %xmm7, %xmm3, %xmm3
    vmulsd  %xmm8, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0

    vmovsd  %xmm0, (%rbp,%rax,8)

    inc     %rax
    cmp     %rcx, %rax
    jle     .Lscalar_loop_2

    pop     %rcx

    add     $1, %rdx
    add     %rdi, %r11
    cmp     16(%rsp), %rdx
    jle     .Lj_loop_2

    add     $1, %rcx
    mov     %r9, %r8
    mov     %r10, %r9
    add     %rbp, %r10
    cmp     16(%rsp), %rcx
    jle     .Li_loop_2

    # ---------- End of two kernels ----------
    dec     %r13
    jnz     .Ltsteps_loop

.Lend_tsteps:
    # Epilogue: restore stack and registers
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size heat3d, .-heat3d
