	.text
	.globl heat3d
	.p2align 4
	.type heat3d, @function

# heat3d(tsteps, n, A, B)
# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Early exit checks
    testq   %rdi, %rdi
    jle     .Ldone
    cmpl    $3, %esi
    jl      .Ldone

    # Load constants
    movsd   .LC2(%rip), %xmm5   # 0.125
    movsd   .LC3(%rip), %xmm6   # 6.0

    # Setup: %r14 = n-2 (loop count for i, j)
    leaq    -2(%rsi), %r14

    # %r10 = n * n * 8 (byte stride for i)
    movq    %rsi, %r10
    imulq   %rsi, %r10
    shlq    $3, %r10

    # %r12 = n * 8 (byte stride for j)
    movq    %rsi, %r12
    shlq    $3, %r12

    # Time loop: %rax = tsteps (count down)
    movq    %rdi, %rax

.Ltime:
    decq    %rax
    jl      .Ldone

    # Phase 1: Update B from A
    # src = A (%rdx), dst = B (%rcx)
    movq    %rdx, %r13   # src base
    movq    %rcx, %r15   # dst base
    movq    $1, %rbx     # i = 1

.Li1:
    cmpq    %r14, %rbx
    ja      .Li1done

    # i_offset = (i-1) * n*n*8
    leaq    -1(%rbx), %rax
    imulq   %r10, %rax

    # src_i = src + i_offset
    leaq    (%r13, %rax), %r13
    # dst_i = dst + i_offset
    leaq    (%r15, %rax), %r15

    movq    $1, %r11     # j = 1

.Lj1:
    cmpq    %r14, %r11
    ja      .Lj1done

    # j_offset = (j-1) * n*8
    leaq    -1(%r11), %rax
    imulq   %r12, %rax

    # src_row = src_i + j_offset + 8 (k=1)
    leaq    8(%r13, %rax), %r13
    # dst_row = dst_i + j_offset + 8 (k=1)
    leaq    8(%r15, %rax), %r15

    # k loop: %r8 = 1, limit = n-2 (%r14)
    movq    $1, %r8

.Lk1:
    cmpq    %r14, %r8
    ja      .Lk1done

    # Pointers
    leaq    -8(%r13), %rax      # src[k-1]
    movupd  (%rax), %xmm0
    leaq    16(%r13), %rax      # src[k+1]
    movupd  (%rax), %xmm1
    leaq    -8(%r12), %rax      # src[k-n]
    movupd  (%r13, %rax), %xmm2
    leaq    8(%r12), %rax       # src[k+n]
    movupd  (%r13, %rax), %xmm3
    leaq    -8(%r10), %rax      # src[k-n*n]
    movupd  (%r13, %rax), %xmm4
    leaq    8(%r10), %rax       # src[k+n*n]
    movupd  (%r13, %rax), %xmm7
    movupd  (%r13), %xmm0       # src[k] (reload to xmm0)

    # Laplacian: (src[k-1] + src[k+1] + src[k-n] + src[k+n] + src[k-n*n] + src[k+n*n]) - 6*src[k]
    addsd   %xmm1, %xmm0        # src[k] + src[k+1]
    addsd   %xmm2, %xmm0        # + src[k-n]
    addsd   %xmm3, %xmm0        # + src[k+n]
    addsd   %xmm4, %xmm0        # + src[k-n*n]
    addsd   %xmm7, %xmm0        # + src[k+n*n]
    mulsd   %xmm6, %xmm1        # 6.0 * src[k] (xmm1 was src[k+1], but we overwrote it? No, xmm1 held src[k+1])
                                # Wait, xmm1 holds src[k+1]. We need src[k] for the multiplication.
                                # Let's reload or use a different register.
                                # Actually, xmm0 now holds sum of 6 neighbors.
                                # We need to subtract 6 * src[k].
                                # src[k] is not in a register anymore. We reloaded it into xmm0 at the end of loads, then added to it.
                                # Let's reload src[k] into xmm1 (overwriting src[k+1])
    movupd  (%r13), %xmm1       # src[k]
    mulsd   %xmm6, %xmm1        # 6.0 * src[k]
    subsd   %xmm1, %xmm0        # sum - 6*src[k] = Laplacian

    mulsd   %xmm5, %xmm0        # 0.125 * Laplacian

    # Store to dst
    leaq    -8(%r8), %rax       # dst[k-1] offset from dst_row (which is k=1)
                                # dst_row is at k=1. We want dst[k].
                                # Offset for k is (k-1)*8.
    movq    %r8, %rax
    leaq    -1(%rax), %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %rax
    movupd  %xmm0, (%rax)

    incq    %r8
    jmp     .Lk1
.Lk1done:

    incq    %r11
    jmp     .Lj1
.Lj1done:

    incq    %rbx
    jmp     .Li1
.Li1done:

    # Phase 2: Update A from B
    # src = B (%rcx), dst = A (%rdx)
    movq    %rcx, %r13   # src base
    movq    %rdx, %r15   # dst base
    movq    $1, %rbx     # i = 1

.Li2:
    cmpq    %r14, %rbx
    ja      .Li2done

    # i_offset = (i-1) * n*n*8
    leaq    -1(%rbx), %rax
    imulq   %r10, %rax

    leaq    (%r13, %rax), %r13
    leaq    (%r15, %rax), %r15

    movq    $1, %r11     # j = 1

.Lj2:
    cmpq    %r14, %r11
    ja      .Lj2done

    leaq    -1(%r11), %rax
    imulq   %r12, %rax

    leaq    8(%r13, %rax), %r13
    leaq    8(%r15, %rax), %r15

    movq    $1, %r8

.Lk2:
    cmpq    %r14, %r8
    ja      .Lk2done

    leaq    -8(%r13), %rax
    movupd  (%rax), %xmm0
    leaq    16(%r13), %rax
    movupd  (%rax), %xmm1
    leaq    -8(%r12), %rax
    movupd  (%r13, %rax), %xmm2
    leaq    8(%r12), %rax
    movupd  (%r13, %rax), %xmm3
    leaq    -8(%r10), %rax
    movupd  (%r13, %rax), %xmm4
    leaq    8(%r10), %rax
    movupd  (%r13, %rax), %xmm7
    movupd  (%r13), %xmm0

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    addsd   %xmm7, %xmm0

    movupd  (%r13), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0

    mulsd   %xmm5, %xmm0

    movq    %r8, %rax
    leaq    -1(%rax), %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %rax
    movupd  %xmm0, (%rax)

    incq    %r8
    jmp     .Lk2
.Lk2done:

    incq    %r11
    jmp     .Lj2
.Lj2done:

    incq    %rbx
    jmp     .Li2
.Li2done:

    jmp     .Ltime

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
    .LC2:
        .quad 0x3FC0000000000000  # 0.125
    .LC3:
        .quad 0x4018000000000000  # 6.0

    .section .note.GNU-stack,"",@progbits
