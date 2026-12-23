.section .text
.balign 32
.globl trmv
.type trmv, @function
trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = L, rdx = x, rcx = y
    testq   %rdi, %rdi
    jle     .Lreturn

    movq    %rdi, %r15        # n
    movq    %rsi, %r14        # L
    movq    %rdx, %r13        # x
    movq    %rcx, %r12        # y

    xorq    %rax, %rax        # i = 0
    movq    %r15, %rbx        # rbx = n
    imulq   $8, %rbx, %rbx    # row_stride = n * 8

    .balign 32
.Louter_loop:
    # Check if i >= n
    cmpq    %r15, %rax
    jge     .Lreturn

    vxorpd  %ymm0, %ymm0, %ymm0   # sum_vec = 0

    # Scalar prologue for alignment
    movq    %rax, %r8
    imulq   $8, %r8, %r9          # r9 = i * 8 (byte offset for L[i,0] and x[0])
    testb   $31, (%r14, %r9)      # Check L alignment (dummy check to set flags, real check below)
    # Better: check pointer alignment directly
    movq    %r14, %r10
    addq    %r9, %r10             # r10 = L + i*n*8
    movq    %r13, %r11            # r11 = x
    testb   $31, %r10b
    jne     .Lscalar_prologue_end
    testb   $31, %r11b
    jne     .Lscalar_prologue_end

.Lvector_loop:
    # Check if 4 elements remaining
    movq    %rax, %r8
    addq    $4, %r8
    cmpq    %r15, %r8
    jg      .Lscalar_epilogue

    # Load 4 elements from L row
    vmovapd (%r14, %r9), %ymm1
    # Load 4 elements from x
    vmovapd (%r13, %r9), %ymm2
    # Multiply and accumulate
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $32, %r9
    addq    $4, %rax
    jmp     .Lvector_loop

.Lscalar_prologue_end:
    # Handle misaligned or small i with scalar until aligned or vector loop
    # But for simplicity, fall through to scalar epilogue logic if not aligned
    # Actually, just jump to scalar loop for this row
    jmp     .Lscalar_row_loop

.Lscalar_epilogue:
    # Process remaining elements (0-3) for this row
    cmpq    %r15, %rax
    jge     .Lstore_result

.Lscalar_loop:
    vmovsd  (%r14, %r9), %xmm1
    vmovsd  (%r13, %r9), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r9
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lscalar_loop

.Lstore_result:
    vmovsd  %xmm0, (%r12, %rax, 8)
    incq    %rax
    # Reset for next row
    xorq    %r9, %r9
    vxorpd  %ymm0, %ymm0, %ymm0
    jmp     .Louter_loop

.Lscalar_row_loop:
    # Full scalar row processing (for misaligned pointers)
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r9, %r9
    movq    %rax, %r8
.Lscalar_inner:
    cmpq    %r15, %r8
    jge     .Lstore_result
    vmovsd  (%r14, %r9), %xmm1
    vmovsd  (%r13, %r9), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r9
    incq    %r8
    jmp     .Lscalar_inner

.Lreturn:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmv, .-trmv
