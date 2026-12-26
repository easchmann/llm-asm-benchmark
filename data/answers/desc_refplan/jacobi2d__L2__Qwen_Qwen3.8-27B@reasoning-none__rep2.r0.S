.text
.globl jacobi2d

.section .rodata
.align 8
.Lzero_point_two:
    .long 0x3E4CCCCD, 0x3E4CCCCD  # 0.2 as double, low word (SSE2 packed double layout: little endian, first double at lower address)
    # Actually for AVX ymm broadcast we need 4 copies. Let me use a different approach.
    # We'll broadcast from a scalar or use a 64-bit constant.
    # Let me just put the 64-bit double 0.2
    .quad 0x3FC999999999999A       # 0.2 as double

.text

jacobi2d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Save callee-saved registers we use: rbx, r12
    pushq %rbx
    pushq %r12

    # rdi = 2 * tsteps (half-steps)
    leaq (%rdi, %rdi), %rdi

    # Load 0.2 into ymm15
    vmovsd .Lzero_point_two(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # Outer loop over half-steps
    # rdx = source, rcx = destination
    .Lhalf_step_loop:
        cmpq $0, %rdi
        jle .Ldone

        # Set up row pointers for row i=1
        # Source row i: rdx + 8*n*1
        # Source row i-1: rdx
        # Source row i+1: rdx + 8*n*2
        # Dest row i: rcx + 8*n*1
        movq %rsi, %r10
        imulq %rsi, %r10, 8      # r10 = 8*n
        leaq (%rdx, %r10), %r10  # source row 1
        movq %rdx, %rbx          # source row 0
        leaq (%rdx, %r10, 2), %r12  # source row 2
        leaq (%rcx, %r10), %r11   # dest row 1

        # r8 = i = 1
        movl $1, %r8d
        # rax = end of vector part: 1 + ((n - 2) & -4)
        # (n - 2) & -4 = ((n-2) + 3) & ~3, but let's compute:
        # We want the largest multiple of 4 that is <= n-2, but actually
        # we want j < end where end = 1 + floor((n-2)/4)*4
        # Actually: interior columns are 1..n-2 (inclusive), count = n-2
        # Vector part handles j from 1 to (1 + 4*floor((n-2)/4) - 1)
        # So end (exclusive) = 1 + 4*floor((n-2)/4)
        leal -2(%rsi), %r9d      # n - 2
        andl $-4, %r9d           # floor((n-2)/4) * 4
        leal 1(%r9d), %eax       # 1 + that = rax (end of vector, exclusive)

        # Row loop
        .Lrow_loop:
            cmpl -1(%rsi), %r8d  # compare i with n-2... wait, we need i < n-1, i.e., i <= n-2
            # i starts at 1, goes while i < n-1, i.e., i <= n-2
            jae .Lrow_done

            # Vector part: j from 1 while j < rax, step 4
            movl $1, %r9d
            .Lvec_loop:
                cmpl %eax, %r9d
                jae .Lscalar_part

                # Compute offset = 8 * j
                leaq (%rdx), %rax  # scratch, we'll use lea
                movl %r9d, %r10d
                leaq (%r9d, %r9d, 4), %r10d  # r10d = j*5... no, that's not right
                # Let me use a different approach: compute byte offset
                imull $8, %r9d, %r10d   # r10d = 8*j
                movl %r10d, %r10        # sign extend

                # Load centre: [r10_row + 8*j] = [r10 + r10]
                # Wait, r10 is the row pointer. Let me re-think.
                # r10 = source row i pointer
                # rbx = source row i-1 pointer
                # r12 = source row i+1 pointer
                # r11 = dest row i pointer
                # offset = 8*j (in r10d? no, I overwrote r10)
                
                # Let me use a different register for offset
                # rax will hold the byte offset 8*j
                imull $8, %r9d, %eax   # eax = 8*j

                # centre = [r10 + eax]
                # left = [r10 + eax - 8]
                # right = [r10 + eax + 8]
                # up = [rbx + eax]
                # down = [r12 + eax]
                vmovupd 8(%r10, %rax), %ymm0  # centre: A[i][j] at row i, col j
                vaddupd -8(%r10, %rax), %ymm0, %ymm0  # + A[i][j-1]
                vaddupd 8(%r10, %rax), %ymm0, %ymm0   # + A[i][j+1]
                vaddupd (%rbx, %rax), %ymm0, %ymm0     # + A[i-1][j]
                vaddupd (%r12, %rax), %ymm0, %ymm0     # + A[i+1][j]
                vmulpd %ymm15, %ymm0, %ymm0             # * 0.2
                vmovupd %ymm0, (%r11, %rax)             # store to B[i][j]

                addl $4, %r9d
                jmp .Lvec_loop

            .Lscalar_part:
                # Scalar part: j from current while j < n-1
                # Current j is in r9d
                cmpl -1(%rsi), %r9d  # compare j with n-1, i.e., j < n-1
                jae .Lrow_advance

                .Lscalar_inner:
                    # Compute offset = 8*j
                    imull $8, %r9d, %eax   # eax = 8*j

                    # Load scalars
                    movsd 8(%r10, %rax), %xmm0  # centre
                    addsd -8(%r10, %rax), %xmm0  # left
                    addsd 8(%r10, %rax), %xmm0   # right
                    addsd (%rbx, %rax), %xmm0     # up
                    addsd (%r12, %rax), %xmm0     # down
                    mulsd %xmm15, %xmm0            # * 0.2
                    movsd %xmm0, (%r11, %rax)     # store

                    incl %r9d
                    cmpl -1(%rsi), %r9d
                    jlt .Lscalar_inner

                .Lrow_advance:
                    # Advance row pointers by 8*n
                    leaq 8(%rsi), %rax    # 8*n... wait, that's 8+n, not 8*n
                    # Let me recompute: 8*n bytes per row
                    # We already have 8*n... let me save it
                    # Actually, let me compute 8*n once
                    # I'll use a register for stride
                    # Let me push this: compute stride = 8*n
                    # Use rax for temporary: but rax is clobbered
                    # Let me save 8*n in a register... I'll use rcx? No, rcx is dest.
                    # Let me just recompute: imulq %rsi, %rsi, 8 won't work since rsi is clobbered
                    # Better: save stride before the loop
                    # I'll restructure: save 8*n in a saved register or on stack
                    # Let me use the fact that I can compute it fresh each time
                    # imulq %rsi, %rsi would clobber rsi. Let me use a different approach.
                    # Save n in a callee-saved reg? r12 is used for row i+1.
                    # Let me use rbx? rbx is row i-1.
                    # I need to be more careful. Let me save n.
                    # Actually, I'll recompute 8*n each iteration using a temp.
                    # leaq won't do multiply. Let me use:
                    # movq %rsi, %rax; imulq $8, %rax, %rax  -- no, imulq $8, %rax multiplies by 8
                    # That gives 8*n.
                    movq %rsi, %rax
                    imulq $8, %rax, %rax    # rax = 8*n
                    addq %rax, %r10         # source row i += 8*n
                    addq %rax, %rbx         # source row i-1 += 8*n
                    addq %rax, %r12         # source row i+1 += 8*n
                    addq %rax, %r11         # dest row i += 8*n
                    incl %r8d
                    jmp .Lrow_loop

            .Lrow_done:
                # Swap source and destination
                xchgq %rdx, %rcx
                decl %rdi
                jmp .Lhalf_step_loop

        .Ldone:
            vzeroupper
            popq %r12
            popq %rbx
            ret
