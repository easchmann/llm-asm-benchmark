    .text
    .globl  atax
    .type   atax, @function

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    
    # Save original values we need in caller-saved registers only
    # r11 will hold n, r10 will hold x pointer
    
    mov     %rsi, %r11          # r11 = n
    mov     %rcx, %r10          # r10 = x pointer
    
    # Zero out y (length n)
    mov     %r11, %rax
    and     $-4, %rax           # rax = n & ~3 (vector count)
    xor     %ecx, %ecx          # j = 0
    vxorpd  %xmm0, %xmm0, %xmm0

.Lzero_vec:
    cmp     %rax, %rcx
    jge     .Lzero_tail
    vmovupd %xmm0, (%r8,%rcx,8)
    vmovupd %xmm0, 16(%r8,%rcx,8)
    add     $4, %rcx
    jmp     .Lzero_vec

.Lzero_tail:
    cmp     %r11, %rcx
    jge     .Lzero_done
    vmovsd  %xmm0, (%r8,%rcx,8)
    inc     %rcx
    jmp     .Lzero_tail
.Lzero_done:

    # ---- Loop over rows ----
    # rdi = m counter, rdx = A, r9 = tmp
    
.Lrow_loop:
    test    %rdi, %rdi
    jle     .Ldone

    # ---- Dot product s = sum(A[i][j] * x[j]) ----
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0 (4 partial sums)
    xor     %ecx, %ecx            # j = 0

    # Compute vector end = n & ~3
    mov     %r11, %rax
    and     $-4, %rax

.Ldot_vec:
    cmp     %rax, %rcx
    jge     .Ldot_vec_done
    vmovupd (%rdx,%rcx,8), %ymm1
    vmovupd (%r10,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rcx
    jmp     .Ldot_vec
.Ldot_vec_done:
    # horizontally add ymm0 -> scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # xmm0[0] = s

    # scalar tail
.Ldot_tail:
    cmp     %r11, %rcx
    jge     .Ldot_tail_done
    vmovsd  (%rdx,%rcx,8), %xmm1
    vmovsd  (%r10,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rcx
    jmp     .Ldot_tail
.Ldot_tail_done:
    # store s = xmm0[0] into tmp[i]
    vmovsd  %xmm0, (%r9)

    # ---- Update y[j] += A[i][j] * s ----
    vbroadcastsd (%r9), %ymm3     # ymm3 = s in all 4 lanes
    xor     %ecx, %ecx            # j = 0

    # rax still contains n & ~3 from before
.Lupd_vec:
    cmp     %rax, %rcx
    jge     .Lupd_vec_done
    vmovupd (%rdx,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r8,%rcx,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%rcx,8)
    add     $4, %rcx
    jmp     .Lupd_vec
.Lupd_vec_done:

.Lupd_tail:
    cmp     %r11, %rcx
    jge     .Lupd_tail_done
    vmovsd  (%rdx,%rcx,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r8,%rcx,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r8,%rcx,8)
    inc     %rcx
    jmp     .Lupd_tail
.Lupd_tail_done:

    # advance pointers and row counter
    mov     %r11, %rax
    shl     $3, %rax
    add     %rax, %rdx           # A += n*8
    add     $8, %r9              # tmp++
    dec     %rdi                 # --remaining rows
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   atax, .-atax
