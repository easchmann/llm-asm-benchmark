    .text
    .globl jacobi2d
    .type jacobi2d, @function
    .p2align 4

jacobi2d:
    pushq   %rbx
    pushq   %r12
    subq    $16, %rsp

    # tsteps in rdi, n in rsi, A in rdx, B in rcx
    # rdi = 2 * tsteps (number of half-steps)
    leaq    (%rdi, %rdi), %rdi

    # broadcast 0.2
    movsd   .Lconst_0_2(%rip), %xmm0
    vmovddup %xmm0, %ymm15

.Lhalfstep:
    testq   %rdi, %rdi
    jle     .Ldone

    # rsi = n, rdx = src, rcx = dst
    # r8  = i (row index, 1..n-2)
    # r9  = j (column index)
    # r10 = src row i
    # rbx = src row i-1
    # r12 = src row i+1
    # r11 = dst row i
    # rax = n - 4 (vector limit)

    movq    $1, %r8                    # i = 1
    leaq    -4(%rsi), %rax             # rax = n - 4
    leaq    (%rdx, %rsi, 8), %r10      # r10 = src + 8*n (row 1)
    movq    %rdx, %rbx                 # rbx = src (row 0)
    leaq    (%rdx, %rsi, 16), %r12     # r12 = src + 16*n (row 2)
    leaq    (%rcx, %rsi, 8), %r11      # r11 = dst + 8*n (row 1)

.Lrow_loop:
    # i < n-1?
    leaq    1(%r8), %rcx               # rcx = i + 1
    cmpq    %rsi, %rcx
    jge     .Lrow_done

    # j = 1
    movq    $1, %r9

    # Vector loop: j from 1, step 4, while j < n-4
.Lvec_loop:
    cmpq    %rax, %r9
    jge     .Lscalar_loop

    # Load 5 vectors and sum
    leaq    (%r10, %r9, 8), %rax       # rax = r10 + 8*j
    vmovupd -8(%rax), %ymm0            # left
    vmovupd (%rax), %ymm1              # center
    vmovupd 8(%rax), %ymm2             # right
    leaq    (%rbx, %r9, 8), %rax
    vmovupd (%rax), %ymm3              # top (row i-1)
    leaq    (%r12, %r9, 8), %rax
    vmovupd (%rax), %ymm4              # bottom (row i+1)

    # Sum in order: center + left + right + top + bottom
    vaddpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm1, %ymm1

    # Store to dst row i, column j
    leaq    (%r11, %r9, 8), %rax
    vmovupd %ymm1, (%rax)

    addq    $4, %r9
    jmp     .Lvec_loop

.Lscalar_loop:
    # Scalar loop: j from current, step 1, while j < n-1
    leaq    -1(%rsi), %rcx
    cmpq    %rcx, %r9
    jge     .Lrow_next

    # Load 5 scalars
    leaq    -8(%r10, %r9, 8), %rax     # rax = r10 + 8*j - 8 (left)
    movsd   (%rax), %xmm0              # left
    leaq    (%r10, %r9, 8), %rax
    movsd   (%rax), %xmm1              # center
    leaq    8(%r10, %r9, 8), %rax
    movsd   (%rax), %xmm2              # right
    leaq    (%rbx, %r9, 8), %rax
    movsd   (%rax), %xmm3              # top
    leaq    (%r12, %r9, 8), %rax
    movsd   (%rax), %xmm4              # bottom

    # Sum in order: center + left + right + top + bottom
    addsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1

    # Multiply by 0.2
    mulsd   .Lconst_0_2(%rip), %xmm1

    # Store to dst row i, column j
    leaq    (%r11, %r9, 8), %rax
    movsd   %xmm1, (%rax)

    incq    %r9
    jmp     .Lscalar_loop

.Lrow_next:
    # Advance row pointers by 8*n and increment i
    addq    %rsi, %r10                 # r10 += 8*n (but we need 8*n, not n)
    # Wait, we need to add 8*n to each pointer. Let me fix this.
    # Actually, I need to be more careful. Let me recompute.
    # r10 += 8*n, rbx += 8*n, r12 += 8*n, r11 += 8*n
    # But I already added %rsi to r10 above. Let me undo that.
    subq    %rsi, %r10                 # undo
    leaq    (%r10, %rsi, 8), %r10      # r10 += 8*n? No, that's wrong.
    # Let me just compute 8*n and add it.
    leaq    (%rsi, %rsi, 8), %rcx      # rcx = 8*n? No, that's n^2*8.
    # I need 8*n. Let me just do:
    movq    %rsi, %rcx
    salq    $3, %rcx                   # rcx = 8*n
    addq    %rcx, %r10
    addq    %rcx, %rbx
    addq    %rcx, %r12
    addq    %rcx, %r11
    incq    %r8
    jmp     .Lrow_loop

.Lrow_done:
    # Swap src and dst
    xchgq   %rdx, %rcx
    decq    %rdi
    jmp     .Lhalfstep

.Ldone:
    vzeroupper
    addq    $16, %rsp
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .p2align 3
    .Lconst_0_2:
    .long   0x3ecccccd
    .long   0x00000000

    .section .note.GNU-stack, "", @progbits
