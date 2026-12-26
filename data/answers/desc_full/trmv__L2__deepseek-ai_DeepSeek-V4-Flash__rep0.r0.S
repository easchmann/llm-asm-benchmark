    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Arguments:
    #   rdi = n (long)
    #   rsi = L (const double*)
    #   rdx = x (const double*)
    #   rcx = y (double*)
    
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13

    # We'll keep n in rbx, L in r12, x in r13, y in r14
    mov     %rdi, %rbx          # n
    mov     %rsi, %r12          # L
    mov     %rdx, %r13          # x
    mov     %rcx, %r14          # y

    # Initialize y to zero (needed for accumulation)
    xor     %eax, %eax
    # Loop to zero y[0..n-1]
    test    %rbx, %rbx
    jle     .Ldone              # should not happen since n>=1, but safe

    # Compute number of doubles that fit in ymm: 4
    # We'll handle remainder with scalar

    mov     %rbx, %rcx          # counter for zeroing
    xor     %edx, %edx
.Lzero_loop:
    movsd   %xmm0, (%r14,%rdx,8)
    inc     %rdx
    dec     %rcx
    jnz     .Lzero_loop

    # Main computation: for i = 0..n-1
    #   sum = 0
    #   for j = 0..i
    #       sum += L[i*n + j] * x[j]
    #   y[i] = sum

    xor     %r8, %r8            # i = 0 (row index)

.Lrow_loop:
    # For row i, we need to sum L[i*n + j] * x[j] for j=0..i
    xor     %r9, %r9            # j = 0 (col index)
    xorpd   %xmm0, %xmm0        # sum = 0.0

    # Since i can be large, we'll process in chunks of 4 (AVX2)
    # Compute row offset: i*n
    mov     %r8, %rax
    imul    %rbx, %rax          # i*n
    lea     (%r12,%rax,8), %r10 # L_row = L + i*n*8

.Lcol_loop:
    # Process 4 elements at a time if possible
    mov     %rbx, %rcx          # remaining columns = n (col index limit is i)
    # Actually limit is i, not n, so we need to compute limit = i+1
    lea     1(%r8), %rcx        # limit = i+1
    sub     %r9, %rcx           # remaining = limit - j
    cmp     $4, %rcx
    jl      .Lscalar_loop

    # AVX2 4-wide loop
.Lvec_loop:
    # Load 4 doubles from L[row + j*4]
    vmovupd (%r10,%r9,8), %ymm1
    # Load 4 doubles from x[j] (j = col)
    vmovupd (%r13,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0
    add     $4, %r9
    sub     $4, %rcx
    cmp     $4, %rcx
    jge     .Lvec_loop

    # Handle remainder
.Lscalar_loop:
    test    %rcx, %rcx
    jle     .Lrow_done
    # Scalar multiply-add
    movsd   (%r10,%r9,8), %xmm1
    mulsd   (%r13,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %r9
    dec     %rcx
    jmp     .Lscalar_loop

.Lrow_done:
    # Store y[i]
    movsd   %xmm0, (%r14,%r8,8)
    # Increment row
    inc     %r8
    cmp     %rbx, %r8
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size trmv, .-trmv
