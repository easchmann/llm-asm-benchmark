    .globl scal
    .type scal, @function

scal:
    # void scal(long n, double a, double *x)
    #
    # System V calling convention for x86-64:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double *)
    #
    # We need to compute x[i] = a * x[i] for i = 0..n-1

    movq    %rdi, %r8          # save n in r8
    movq    %rsi, %r9          # r9 = x pointer

    # We need a broadcasted version of 'a' for vmulpd
    # Use a stack slot to broadcast
    pushq   %rax
    pushq   %rcx
    pushq   %rdx
    pushq   %r8
    pushq   %r9
    subq    $16, %rsp          # ensure 16-byte alignment after pushes (5 pushes = 40 bytes, 40 mod 16 = 8, so add 8 more to get 48 which is 16*3)
    
    # Actually let's be more careful with alignment. 
    # At function entry, rsp is 16-byte aligned (per ABI).
    # We need to save some registers. Let's use a simpler approach.

    popq    %r9
    popq    %r8
    popq    %rdx
    popq    %rcx
    popq    %rax
    addq    $16, %rsp

    # Let's try a different approach: use a memory location on the stack for broadcasting
    # First, save callee-saved registers we'll use: r12, r13, r14, r15 maybe
    # But we only need r8, r9 which are caller-saved, so we can use them freely.
    
    # Let's allocate 32 bytes on stack to ensure alignment and space
    subq    $32, %rsp
    
    # Store 'a' on stack for broadcasting
    movsd   %xmm0, (%rsp)
    
    # Now broadcast from stack
    vbroadcastsd (%rsp), %ymm0  # ymm0 has 'a' in all 4 lanes

    movq    %r8, %rcx           # rcx = n (loop counter)
    movq    %r9, %r11           # r11 = x pointer (we can use r11 as it's caller-saved)
    
    # Main loop: process 4 doubles at a time while we have at least 4
    # We can use a loop with 4-element chunks
    
    # Count in doubles: rcx = n
    # Process in chunks of 4: 32 bytes each
    
    # While rcx >= 4, process 4
    cmpq    $4, %rcx
    jl      .Ltail

.Lmain_loop:
    vmovupd (%r11), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    addq    $32, %r11
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lmain_loop

.Ltail:
    # Handle remainder: rcx is 0, 1, 2, or 3
    cmpq    $3, %rcx
    jle     .Lcheck_2

    # rcx == 3: process 3 doubles
    # We can process 2 with xmm and 1 with scalar, or 3 individual
    # Let's do: load 2, multiply, store; then load 1, multiply, store
    vmovupd (%r11), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1  # Wait, we need broadcasted version for xmm too
    # We have ymm0 with broadcasted 'a'. We can use the low 128 bits.
    vmovapd %ymm0, %xmm0          # xmm0 now has 'a' in both halves
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%r11)
    addq    $16, %r11
    subq    $2, %rcx
    # Now rcx == 1, process 1 more
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11)
    jmp     .Ldone

.Lcheck_2:
    cmpq    $2, %rcx
    jle     .Lcheck_1

    # rcx == 2: process 2 doubles
    vmovapd %ymm0, %xmm0
    vmovupd (%r11), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%r11)
    jmp     .Ldone

.Lcheck_1:
    cmpq    $1, %rcx
    je      .Lone

.Ldone:
    addq    $32, %rsp
    vzeroupper
    ret

.Lone:
    vmovapd %ymm0, %xmm0
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11)
    addq    $32, %rsp
    vzeroupper
    ret

    .size scal, .-scal
