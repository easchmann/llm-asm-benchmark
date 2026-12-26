    .text
    .globl  atax
    .type   atax, @function

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    # No stack usage, no callee-saved registers modified.

    # ---- Zero out y (length n) ----
    mov     %rsi, %r10          # r10 = n
    mov     %rsi, %r11
    and     $-4, %r11           # r11 = n & ~3  (multiple of 4)
    xor     %eax, %eax          # zero for storing
    xor     %edi, %edi          # j = 0

.Lzero_vec:
    cmp     %r11, %rdi
    jge     .Lzero_tail
    movupd  %xmm0, (%r8,%rdi,8)
    movupd  %xmm0, 16(%r8,%rdi,8)
    add     $4, %rdi
    jmp     .Lzero_vec

.Lzero_tail:
    cmp     %rsi, %rdi
    jge     .Lzero_done
    movsd   %xmm0, (%r8,%rdi,8)
    inc     %rdi
    jmp     .Lzero_tail
.Lzero_done:

    # ---- Loop over rows i = 0..m-1 ----
    # rdi will be used as row counter, reinitialize from m.
    mov     %rdi, %rdi         # rdi = m (already there)
    shl     $3, %rsi           # rsi = n * 8  (byte stride per row)
    # rdx = A, r9 = tmp pointer

.Lrow_loop:
    test    %rdi, %rdi
    jle     .Ldone

    # ---- Dot product s = sum(A[i][j] * x[j]) ----
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0 (4 partial sums)
    xor     %r10, %r10            # j = 0
    mov     %r11, %r11            # r11 = vector end

.Ldot_vec:
    cmp     %r11, %r10
    jge     .Ldot_vec_done
    vmovupd (%rdx,%r10,8), %ymm1
    vmovupd (%rcx,%r10,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r10
    jmp     .Ldot_vec
.Ldot_vec_done:
    # horizontally add ymm0 -> scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # xmm0[0] = s

    # scalar tail
.Ldot_tail:
    cmp     %rsi, %r10            # but rsi now is byte stride; use original n? 
    # rsi is changed to 8*n, we need original n for loop bound.
    # Fix: store original n in a register before multiplying.
    # We'll re-map: Better to keep n in a callee-saved? No, we didn't.
    # Instead, we can recompute n from rsi/8 or keep n in another reg.
    # Simplest: keep n in r12? Not allowed (callee-saved).
    # We'll just compute n from rsi/8 when needed.
    mov     %rsi, %rax
    shr     $3, %rax            # rax = n
    cmp     %rax, %r10
    jge     .Ldot_tail_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmovsd  (%rcx,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r10
    jmp     .Ldot_tail
.Ldot_tail_done:
    # store s = xmm0[0] into tmp[i]
    vmovsd  %xmm0, (%r9)

    # ---- Update y[j] += A[i][j] * s ----
    vbroadcastsd (%r9), %ymm3     # ymm3 = s in all 4 lanes
    xor     %r10, %r10            # j = 0

.Lupd_vec:
    cmp     %r11, %r10
    jge     .Lupd_vec_done
    vmovupd (%rdx,%r10,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r8,%r10,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%r10,8)
    add     $4, %r10
    jmp     .Lupd_vec
.Lupd_vec_done:

.Lupd_tail:
    mov     %rsi, %rax
    shr     $3, %rax            # rax = n
    cmp     %rax, %r10
    jge     .Lupd_tail_done
    vmovsd  (%rdx,%r10,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4   # note: ymm3[0] is s
    vmovsd  (%r8,%r10,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r8,%r10,8)
    inc     %r10
    jmp     .Lupd_tail
.Lupd_tail_done:

    # advance pointers and row counter
    add     %rsi, %rdx           # A += n*8
    add     $8, %r9              # tmp++
    dec     %rdi                 # --remaining rows
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   atax, .-atax
