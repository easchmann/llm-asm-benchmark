        .globl trmv
        .text
        .align 16
trmv:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %r8               # r8 = n
        movq    %rdx, %r9               # r9 = L
        movq    %rcx, %r10              # r10 = x
        movq    %r8, %r11               # r11 = y

        xorq    %r12, %r12              # i = 0

row_loop:
        cmpq    %r8, %r12
        jge     done

        # row_start = i * n + i (index of diagonal)
        movq    %r12, %rax
        imulq   %r8, %rax               # rax = i * n
        
        # Save and modify i
        movq    %r12, %r13
        incq    %r13                    # r13 = i + 1
        andq    $~15, %r13              # r13 = (i+1) & ~15
        jz      tiny_row                # if 0, small row (< 16)

        # Vector path
        movq    %r13, %r14
        shrq    $2, %r14                # r14 = iterations (4 wide)
        # We could do 8 wide (ymm), but 4 wide (ymm) is fine. Or 2x ymm?
        # Let's do 4 wide using ymm (4 doubles).

        # Load state
        vxorpd  %ymm0, %ymm0, %ymm0

        # row_start = i*n + i
        addq    %r12, %rax
        leaq    (%r9, %rax, 8), %rbx    # rbx = &L[i][i]  (but wait, used idx 0..i)
        # Actually should start at L[i][0] = i*n
        # Let's fix:
        # rbx = &L[i][0]
        # rbp = &x[0]
        
        # Let's recompute row_start
        # actually easier to use saved r12 and r8
        movq    %r12, %rax
        imulq   %r8, %rax               # rax = i * n
        leaq    (%r9, %rax, 8), %rbx    # rbx = &L[i][0]
        leaq    (%r10), %rbp            # rbp = &x[0]

vec_loop4:
        vmovupd (%rbx), %ymm2
        vmovupd (%rbp), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm0
        addq    $32, %rbx
        addq    $32, %rbp
        decq    %r14
        jnz     vec_loop4

        # reduce
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm2      # xmm2 = total

        # Now tail: remaining = (i+1) - r13
        movq    %r13, %r14
        movq    %r12, %rax
        incq    %rax                     # rax = i+1
        subq    %r14, %rax               # rax = remaining
        jle     store_y

        # rbx and rbp already advanced to tail
tail_loop:
        vmovsd  (%rbx), %xmm3
        vmulsd  (%rbp), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %rbx
        addq    $8, %rbp
        decq    %rax
        jnz     tail_loop

store_y:
        vmovsd  %xmm2, (%r11)
        addq    $8, %r11
        incq    %r12
        jmp     row_loop

tiny_row:
        # very small row (i+1 < 16), just use vector of 4 if possible else scalar
        # Use scalar directly for simplicity and avoid branches
        movq    %r12, %rax
        imulq   %r8, %rax
        leaq    (%r9, %rax, 8), %rbx
        leaq    (%r10), %rbp
        xorpd   %xmm2, %xmm2
        movq    %r12, %rcx
        incq    %rcx
tiny_loop:
        vmovsd  (%rbx), %xmm3
        vmulsd  (%rbp), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %rbx
        addq    $8, %rbp
        decq    %rcx
        jnz     tiny_loop

        vmovsd  %xmm2, (%r11)
        addq    $8, %r11
        incq    %r12
        jmp     row_loop

done:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
