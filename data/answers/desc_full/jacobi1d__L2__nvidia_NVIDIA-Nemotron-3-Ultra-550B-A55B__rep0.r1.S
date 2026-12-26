.section .rodata
.align 32
one_third:
.double 0.33333333333333331

.section .text
.globl jacobi1d
.type jacobi1d, @function
.p2align 4
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov     %rdi, %r8           # r8 = tsteps (outer loop counter)
    test    %r8, %r8
    jle     .Lend               # return if tsteps <= 0 (spec says >=1, but safe)

    # Load 1/3 into ymm3 (broadcast to all 4 lanes)
    vmovsd  one_third(%rip), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Precompute loop limits (byte offsets)
    # r11 = (n-2)*8  (last interior element byte offset)
    # r10 = r11 - 24 (vector loop limit: last starting offset for a 4-element chunk)
    mov     %rsi, %r11
    sub     $2, %r11
    shl     $3, %r11            # r11 = (n-2)*8
    mov     %r11, %r10
    sub     $24, %r10           # r10 = r11 - 24

.Louter:
    # ============================================================
    # Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i=1..n-2
    # ============================================================
    mov     $8, %r9             # r9 = byte offset for i=1
    cmp     $32, %r11
    jl      .LscalarB_start     # fewer than 4 interior points -> skip vector loop

.LvecB_loop:
    vmovupd -8(%rdx,%r9), %ymm0     # A[i-1]
    vmovupd (%rdx,%r9), %ymm1       # A[i]
    vmovupd 8(%rdx,%r9), %ymm2      # A[i+1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r9)       # store B[i]
    add     $32, %r9                # advance by 4 elements (32 bytes)
    cmp     %r10, %r9
    jle     .LvecB_loop

.LscalarB_start:
.LscalarB_loop:
    cmp     %r11, %r9
    jg      .LscalarB_done
    vmovsd  -8(%rdx,%r9), %xmm0     # A[i-1]
    vmovsd  (%rdx,%r9), %xmm1       # A[i]
    vmovsd  8(%rdx,%r9), %xmm2      # A[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0     # xmm3 holds 1/3 in low 64 bits
    vmovsd  %xmm0, (%rcx,%r9)       # store B[i]
    add     $8, %r9
    jmp     .LscalarB_loop
.LscalarB_done:

    # ============================================================
    # Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i=1..n-2
    # ============================================================
    mov     $8, %r9             # reset byte offset to i=1
    cmp     $32, %r11
    jl      .LscalarA_start

.LvecA_loop:
    vmovupd -8(%rcx,%r9), %ymm0     # B[i-1]
    vmovupd (%rcx,%r9), %ymm1       # B[i]
    vmovupd 8(%rcx,%r9), %ymm2      # B[i+1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r9)       # store A[i]
    add     $32, %r9
    cmp     %r10, %r9
    jle     .LvecA_loop

.LscalarA_start:
.LscalarA_loop:
    cmp     %r11, %r9
    jg      .LscalarA_done
    vmovsd  -8(%rcx,%r9), %xmm0     # B[i-1]
    vmovsd  (%rcx,%r9), %xmm1       # B[i]
    vmovsd  8(%rcx,%r9), %xmm2      # B[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r9)       # store A[i]
    add     $8, %r9
    jmp     .LscalarA_loop
.LscalarA_done:

    dec     %r8
    jnz     .Louter

.Lend:
    ret

.size jacobi1d, .-jacobi1d
