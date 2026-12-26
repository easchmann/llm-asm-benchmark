    .text
    .globl  atax
    .type   atax, @function

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    
    # Save original m and n and x pointer
    mov     %rdi, %r12          # r12 = m
    mov     %rsi, %r13          # r13 = n
    mov     %rcx, %r10          # r10 = x pointer
    mov     %r8, %r11           # r11 = y pointer

    # Compute n*8 for row stride
    mov     %r13, %rax
    shl     $3, %rax            # rax = n*8
    mov     %rax, %r14          # r14 = n*8

    # ---- Zero out y (length n) ----
    mov     %r13, %rax
    and     $-4, %rax           # rax = n & ~3 (vector count)
    xor     %ebx, %ebx          # j = 0
    vxorpd  %xmm0, %xmm0, %xmm0

.Lzero_vec:
    cmp     %rax, %rbx
    jge     .Lzero_tail
    movupd  %xmm0, (%r11,%rbx,8)
    movupd  %xmm0, 16(%r11,%rbx,8)
    add     $4, %rbx
    jmp     .Lzero_vec

.Lzero_tail:
    cmp     %r13, %rbx
    jge     .Lzero_done
    movsd   %xmm0, (%r11,%rbx,8)
    inc     %rbx
    jmp     .Lzero_tail
.Lzero_done:

    # ---- Loop over rows ----
    # rdx = A, r9 = tmp, r12 = m counter, r14 = n*8 stride

.Lrow_loop:
    test    %r12, %r12
    jle     .Ldone

    # ---- Dot product s = sum(A[i][j] * x[j]) ----
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0 (4 partial sums)
    xor     %rbx, %rbx            # j = 0

    # Compute vector end = n & ~3
    mov     %r13, %rax
    and     $-4, %rax

.Ldot_vec:
    cmp     %rax, %rbx
    jge     .Ldot_vec_done
    vmovupd (%rdx,%rbx,8), %ymm1
    vmovupd (%r10,%rbx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rbx
    jmp     .Ldot_vec
.Ldot_vec_done:
    # horizontally add ymm0 -> scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # xmm0[0] = s

    # scalar tail
.Ldot_tail:
    cmp     %r13, %rbx
    jge     .Ldot_tail_done
    vmovsd  (%rdx,%rbx,8), %xmm1
    vmovsd  (%r10,%rbx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rbx
    jmp     .Ldot_tail
.Ldot_tail_done:
    # store s = xmm0[0] into tmp[i]
    vmovsd  %xmm0, (%r9)

    # ---- Update y[j] += A[i][j] * s ----
    vbroadcastsd (%r9), %ymm3     # ymm3 = s in all 4 lanes
    xor     %rbx, %rbx            # j = 0

    # Compute vector end again (still in rax from before)
.Lupd_vec:
    cmp     %rax, %rbx
    jge     .Lupd_vec_done
    vmovupd (%rdx,%rbx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r11,%rbx,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rbx,8)
    add     $4, %rbx
    jmp     .Lupd_vec
.Lupd_vec_done:

.Lupd_tail:
    cmp     %r13, %rbx
    jge     .Lupd_tail_done
    vmovsd  (%rdx,%rbx,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r11,%rbx,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rbx,8)
    inc     %rbx
    jmp     .Lupd_tail
.Lupd_tail_done:

    # advance pointers and row counter
    add     %r14, %rdx           # A += n*8
    add     $8, %r9              # tmp++
    dec     %r12                 # --remaining rows
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   atax, .-atax
