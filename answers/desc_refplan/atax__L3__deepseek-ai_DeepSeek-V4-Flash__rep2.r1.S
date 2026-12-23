    .text
    .globl  atax
    .type   atax, @function

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    
    # Save original n for later use
    mov     %rsi, %r10          # r10 = n (original)
    # Compute n*8 for row stride, but keep r10 = n
    shl     $3, %rsi            # rsi = n*8 (row stride)

    # ---- Zero out y (length n) ----
    mov     %r10, %r11
    and     $-4, %r11           # r11 = n & ~3
    xor     %eax, %eax          # zero register
    xor     %edi, %edi          # j = 0

.Lzero_vec:
    cmp     %r11, %rdi
    jge     .Lzero_tail
    movupd  %xmm0, (%r8,%rdi,8)
    movupd  %xmm0, 16(%r8,%rdi,8)
    add     $4, %rdi
    jmp     .Lzero_vec

.Lzero_tail:
    cmp     %r10, %rdi
    jge     .Lzero_done
    movsd   %xmm0, (%r8,%rdi,8)
    inc     %rdi
    jmp     .Lzero_tail
.Lzero_done:

    # ---- Loop over rows ----
    # rdi is still m, but we need it for the row counter
    # We'll use r11 as the row counter, since we need rdi for temp later
    mov     %rdi, %r11          # r11 = m (row counter)
    # rdx = A, r9 = tmp pointer

.Lrow_loop:
    test    %r11, %r11
    jle     .Ldone

    # ---- Dot product s = sum(A[i][j] * x[j]) ----
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0 (4 partial sums)
    xor     %rdi, %rdi            # j = 0

.Ldot_vec:
    cmp     %r11_end, %rdi        # We'll use rax for vector end
    # Actually, let's just compute r11_end dynamically: use rax
    mov     %r10, %rax
    and     $-4, %rax
    cmp     %rax, %rdi
    jge     .Ldot_vec_done
    vmovupd (%rdx,%rdi,8), %ymm1
    vmovupd (%rcx,%rdi,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rdi
    jmp     .Ldot_vec
.Ldot_vec_done:
    # horizontally add ymm0 -> scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # xmm0[0] = s

    # scalar tail
.Ldot_tail:
    cmp     %r10, %rdi
    jge     .Ldot_tail_done
    vmovsd  (%rdx,%rdi,8), %xmm1
    vmovsd  (%rcx,%rdi,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rdi
    jmp     .Ldot_tail
.Ldot_tail_done:
    # store s = xmm0[0] into tmp[i]
    vmovsd  %xmm0, (%r9)

    # ---- Update y[j] += A[i][j] * s ----
    vbroadcastsd (%r9), %ymm3     # ymm3 = s in all 4 lanes
    xor     %rdi, %rdi            # j = 0

.Lupd_vec:
    mov     %r10, %rax
    and     $-4, %rax
    cmp     %rax, %rdi
    jge     .Lupd_vec_done
    vmovupd (%rdx,%rdi,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r8,%rdi,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%rdi,8)
    add     $4, %rdi
    jmp     .Lupd_vec
.Lupd_vec_done:

.Lupd_tail:
    cmp     %r10, %rdi
    jge     .Lupd_tail_done
    vmovsd  (%rdx,%rdi,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r8,%rdi,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r8,%rdi,8)
    inc     %rdi
    jmp     .Lupd_tail
.Lupd_tail_done:

    # advance pointers and row counter
    add     %rsi, %rdx           # A += n*8
    add     $8, %r9              # tmp++
    dec     %r11                 # --remaining rows
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   atax, .-atax
