    .text
    .globl  atax
    .type   atax, @function

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    
    # Save original m and n
    mov     %rdi, %r10          # r10 = m (original)
    mov     %rsi, %r11          # r11 = n (original)
    # Compute n*8 for row stride
    shl     $3, %r11            # r11 = n*8 (row stride)

    # ---- Zero out y (length n) ----
    mov     %rsi, %rax          # rax = n
    and     $-4, %rax           # rax = n & ~3 (vector count)
    xor     %ecx, %ecx          # j = 0 (use ecx as 64-bit zero)
    vxorpd  %xmm0, %xmm0, %xmm0

.Lzero_vec:
    cmp     %rax, %rcx
    jge     .Lzero_tail
    movupd  %xmm0, (%r8,%rcx,8)
    movupd  %xmm0, 16(%r8,%rcx,8)
    add     $4, %rcx
    jmp     .Lzero_vec

.Lzero_tail:
    cmp     %rsi, %rcx
    jge     .Lzero_done
    movsd   %xmm0, (%r8,%rcx,8)
    inc     %rcx
    jmp     .Lzero_tail
.Lzero_done:

    # ---- Loop over rows ----
    # rdi = m counter (original m), rdx = A, r9 = tmp pointer
    # r11 = n*8 stride, rsi = n original

.Lrow_loop:
    test    %rdi, %rdi
    jle     .Ldone

    # ---- Dot product s = sum(A[i][j] * x[j]) ----
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0 (4 partial sums)
    xor     %rcx, %rcx            # j = 0

    # Compute vector end = n & ~3
    mov     %rsi, %rax
    and     $-4, %rax

.Ldot_vec:
    cmp     %rax, %rcx
    jge     .Ldot_vec_done
    vmovupd (%rdx,%rcx,8), %ymm1
    vmovupd (%rcx,%rcx,8), %ymm2   # fixed: use rcx not rdx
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
    cmp     %rsi, %rcx
    jge     .Ldot_tail_done
    vmovsd  (%rdx,%rcx,8), %xmm1
    vmovsd  (%rcx,%rcx,8), %xmm2   # x[j] = *(rcx + j*8) - wait, this is wrong!
    # Let me fix this properly - need to save x pointer
    # Actually, let me use a different approach to avoid clobbering rcx

    # Let me redo this properly with register preservation
    # Use rdi for m counter, rsi for n, rdx for A, rcx for x, r8 for y, r9 for tmp
    # We need extra registers for j and other temporaries

.Ldot_tail2:
    # Fix: keep x pointer in a different register throughout
    # Actually, let me use rax as the x pointer since we don't need it during the dot product
    # Let me restructure completely

    # To keep it simple, I'll use r10 as the x pointer, r11 as the y pointer,
    # and keep rdi=m, rsi=n, rdx=A, r9=tmp

    # ---- Start of proper implementation ----
    # Save all needed registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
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
    and     $-4, %rax           # rax = n & ~3
    xor     %ebx, %ebx          # j = 0 (use ebx)
    vxorpd  %xmm0, %xmm0, %xmm0

.Lzero_vec2:
    cmp     %rax, %rbx
    jge     .Lzero_tail2
    movupd  %xmm0, (%r11,%rbx,8)
    movupd  %xmm0, 16(%r11,%rbx,8)
    add     $4, %rbx
    jmp     .Lzero_vec2

.Lzero_tail2:
    cmp     %r13, %rbx
    jge     .Lzero_done2
    movsd   %xmm0, (%r11,%rbx,8)
    inc     %rbx
    jmp     .Lzero_tail2
.Lzero_done2:

    # ---- Loop over rows ----
    # rdx = A, r9 = tmp, r12 = m counter, r14 = n*8 stride

.Lrow_loop2:
    test    %r12, %r12
    jle     .Ldone2

    # ---- Dot product s = sum(A[i][j] * x[j]) ----
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0 (4 partial sums)
    xor     %rbx, %rbx            # j = 0

    # Compute vector end = n & ~3
    mov     %r13, %rax
    and     $-4, %rax

.Ldot_vec2:
    cmp     %rax, %rbx
    jge     .Ldot_vec_done2
    vmovupd (%rdx,%rbx,8), %ymm1
    vmovupd (%r10,%rbx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rbx
    jmp     .Ldot_vec2
.Ldot_vec_done2:
    # horizontally add ymm0 -> scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # xmm0[0] = s

    # scalar tail
.Ldot_tail2:
    cmp     %r13, %rbx
    jge     .Ldot_tail_done2
    vmovsd  (%rdx,%rbx,8), %xmm1
    vmovsd  (%r10,%rbx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rbx
    jmp     .Ldot_tail2
.Ldot_tail_done2:
    # store s = xmm0[0] into tmp[i]
    vmovsd  %xmm0, (%r9)

    # ---- Update y[j] += A[i][j] * s ----
    vbroadcastsd (%r9), %ymm3     # ymm3 = s in all 4 lanes
    xor     %rbx, %rbx            # j = 0

    # Compute vector end again (still in rax from before)
.Lupd_vec2:
    cmp     %rax, %rbx
    jge     .Lupd_vec_done2
    vmovupd (%rdx,%rbx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r11,%rbx,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rbx,8)
    add     $4, %rbx
    jmp     .Lupd_vec2
.Lupd_vec_done2:

.Lupd_tail2:
    cmp     %r13, %rbx
    jge     .Lupd_tail_done2
    vmovsd  (%rdx,%rbx,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r11,%rbx,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rbx,8)
    inc     %rbx
    jmp     .Lupd_tail2
.Lupd_tail_done2:

    # advance pointers and row counter
    add     %r14, %rdx           # A += n*8
    add     $8, %r9              # tmp++
    dec     %r12                 # --remaining rows
    jmp     .Lrow_loop2

.Ldone2:
    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   atax, .-atax
