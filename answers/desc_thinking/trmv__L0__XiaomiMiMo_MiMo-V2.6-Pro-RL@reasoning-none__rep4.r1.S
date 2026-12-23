        .globl trmv
        .text
        .align 16
trmv:
        movq    %rcx, %r8               # r8 = y
        xorl    %ecx, %ecx              # i = 0

outer:
        cmpq    %rdi, %rcx              # if (i >= n) done
        jge     done

        # Compute row start and length
        movq    %rcx, %r10
        imulq   %rsi, %r10              # r10 = i * n
        leaq    1(%rcx), %rcx           # rcx = i + 1 (new i)
        leaq    1(%r10), %r9            # r9 = i * n + 1

        # y[i] = 0.0
        vxorpd  %ymm0, %ymm0, %ymm0
        vcvtss2sd %xmm0, %xmm0, %xmm0   # dummy, just to use xmm0
        vmovsd  %xmm0, (%r8)            # y[i] = 0.0
        addq    $8, %r8                 # r8 = &y[i+1]

        # Trim loop count to multiple of 4, falling back to scalar tail
        movq    %rcx, %r11              # r11 = len = i+1
        andq    $~3, %r11
        jz      scalar_tail

        # vector loop over 4 doubles
        leaq    (%rsi, %r10, 8), %r12   # r12 = &L[i][0]
        leaq    (%rdx, %r10, 8), %r13   # r13 = &x[0] (unused)
        leaq    (%rdx), %r13            # r13 = &x[0]

        shrq    $2, %r11                # r11 = len/4
        vxorpd  %ymm2, %ymm2, %ymm2

vec_loop:
        vmovupd (%r12), %ymm0           # L row chunk
        vmovupd (%r13), %ymm1           # x chunk
        vmulpd  %ymm0, %ymm1, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm2
        addq    $32, %r12
        addq    $32, %r13
        decq    %r11
        jnz     vec_loop

        # Horizontal sum into xmm0
        vextractf128 $1, %ymm2, %xmm1
        vaddpd  %xmm1, %xmm2, %xmm2
        vshufpd $0x1, %xmm2, %xmm2, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm0
        
        # scalar tail
        movq    %rcx, %r11              # r11 = i+1
        andq    $3, %r11
        jz      accumulator

scalar_tail:
        leaq    (%rsi, %r10, 8), %r12   # r12 = &L[i][0]
        leaq    (%rdx), %r13            # r13 = &x[0]
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rcx, %r11              # r11 = i+1
        andq    $3, %r11
        vmovsd  %xmm0, (%rsp)           # Zero-accumulate for scalar
        
        xorq    %r9, %r9                # j

sc_loop:
        cmpq    %r11, %r9
        jge     sc_end
        vmovsd  (%r12), %xmm1
        vmulsd  (%r13), %xmm1, %xmm0
        vaddsd  %xmm0, %xmm2, %xmm2     # accumulate into xmm2
        addq    $8, %r12
        addq    $8, %r13
        incq    %r9
        jmp     sc_loop

sc_end:
        vmovapd %xmm2, %xmm0            # move to xmm0
        jmp     accumulator

accumulator:
        # y[i] += xmm0
        # Check if we already zeroed y[i] above
        subq    $8, %r8
        vaddsd  (%r8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        jmp     outer

done:
        ret
