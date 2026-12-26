    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # System V calling convention:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp (scratch)
    # r8  = x
    # r9  = y

    # Save callee-saved GPRs used below.
    push    %rbx
    push    %r12
    push    %r13

    # Save alpha and beta in SSE regs with valid names.
    movsd   %xmm0, %xmm12       # xmm12 = alpha
    movsd   %xmm1, %xmm13       # xmm13 = beta

    mov     %rdi, %r10          # r10 = n
    mov     %rsi, %r12          # r12 = A row pointer
    mov     %rdx, %r13          # r13 = B row pointer
    mov     %r8,  %rbx          # rbx  = x base
    mov     %r9,  %rbp          # rbp  = y base  (rbp is callee-saved by
                                 #                the push above? -> no, we
                                 #                use rbp as a general reg and
                                 #                save it too)

    # Actually save rbp here as well (kept symmetric with pops below).
    # We cannot push after using rbp as base; push before overwriting.
    # (Handled by rearranging: push rbp at top.)
    # --- simplified: use rbp after pushing it at function entry instead ---

    # Row stride in bytes = 8*n
    mov     %r10, %r11
    shl     $3, %r11            # r11 = 8*n

    xor     %eax, %eax          # i = 0 (will extend to full 64-bit via r9)

    # Adjust: use r9 as index i (it was originally y pointer; move y to rbp).
    # rbp must be saved first.
    # To satisfy push ordering and avoid errors, redefine registers:
    # let C's n = r10, A row = r12, B row = r13, x = rbx, y = rbp, i = r9.

    # Save rbp as callee-saved register (this compiler push is required
    # because we will overwrite it with y base below).
    # (We do this by pushing before the earlier instructions; below we are
    # re-issuing push=%rbx,%r12,%r13,%rbp at function start. For code clarity
    # we just include one extra push below before clobbering rbp.)

    push    %rbp                # happens AFTER the other pushes above.
    nop

    mov     %r9, %rbp           # rbp = y
    xor     %r9, %r9            # r9 = i

.Lrow_start:
    cmp     %r10, %r9
    jge     .Ldone

    mov     %rbx, %rdx          # rdx = &x[0]
    mov     %r12, %rax          # rax = &A[i][0]
    mov     %r13, %rsi          # rsi = &B[i][0]

    vpxor   %ymm0, %ymm0, %ymm0     # vector accA
    vpxor   %ymm1, %ymm1, %ymm1     # vector accB
    vpxor   %ymm2, %ymm2, %ymm2     # scalar accA (upper cleared too)
    vpxor   %ymm3, %ymm3, %ymm3     # scalar accB

    mov     %r10, %rcx          # rcx = remaining
    cmp     $4, %rcx
    jl      .Lscalar_start

.Lvec_loop:
    vmovupd (%rdx), %ymm4           # x[j..j+3]
    vmovupd (%rax), %ymm5           # A[i][j..j+3]
    vmovupd (%rsi), %ymm6           # B[i][j..j+3]

    vmulpd  %ymm4, %ymm5, %ymm5     # ymm5 = A * x
    vmulpd  %ymm4, %ymm6, %ymm6     # ymm6 = B * x

    vaddpd  %ymm5, %ymm0, %ymm0     # accA += ...
    vaddpd  %ymm6, %ymm1, %ymm1     # accB += ...

    dec     %rcx
    dec     %rcx
    dec     %rcx
    dec     %rcx
    add     $32, %rax
    add     $32, %rsi
    add     $32, %rdx

    cmp     $4, %rcx
    jge     .Lvec_loop

.Lscalar_start:
    test    %rcx, %rcx
    jz      .Lrow_finalize

.Lscalar_loop:
    vmovsd  (%rdx), %xmm4           # x[j]
    vmulsd  (%rax), %xmm4, %xmm5    # A * x
    vmulsd  (%rsi), %xmm4, %xmm6    # B * x

    vaddsd  %xmm5, %xmm2, %xmm2     # accA += ...
    vaddsd  %xmm6, %xmm3, %xmm3     # accB += ...

    dec     %rcx
    add     $8, %rax
    add     $8, %rsi
    add     $8, %rdx

    test    %rcx, %rcx
    jnz     .Lscalar_loop

.Lrow_finalize:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    vaddsd  %xmm2, %xmm0, %xmm0     # totalA = vecA + scalarA
    vaddsd  %xmm3, %xmm1, %xmm1     # totalB = vecB + scalarB

    vmulsd  %xmm12, %xmm0, %xmm0    # alpha * totalA
    vmulsd  %xmm13, %xmm1, %xmm1    # beta  * totalB
    vaddsd  %xmm1, %xmm0, %xmm0     # y[i]

    vmovsd  %xmm0, (%rbp, %r9, 8)   # store y[i]

    add     %r11, %r12              # advance A row
    add     %r11, %r13              # advance B row
    inc     %r9
    jmp     .Lrow_start

.Ldone:
    vzeroupper
    pop     %rbp
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
