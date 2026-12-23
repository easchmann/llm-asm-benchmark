    .globl scal

scal:
    # On entry: rdi = n, xmm0 = a, rsi = x
    # System V: caller-saved regs are free to use.

    # Save n and compute vector part size
    movq    %rdi, %r8          # r8 = n
    andq    $-4, %rdi          # rdi = n & ~3 (multiple of 4)

    # Broadcast a (in xmm0) to ymm0 via stack
    pushq   %rax               # save rax (caller-saved, but let's be safe... actually caller-saved so we can clobber)
    subq    $32, %rsp
    movsd   %xmm0, 24(%rsp)
    vbroadcastsd 24(%rsp), %ymm0

    # Vector loop: process 4 elements at a time
    # Use rdx as element counter (i)
    xorl    %edx, %edx

    # Check if there's a vector part
    cmpq    $0, %rdi
    jle     .Lscalar_entry

.Lvector_loop:
    # i = rdx
    vmovapd 0(%rsi, %rdx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovapd %ymm1, 0(%rsi, %rdx, 8)
    addq    $4, %rdx
    cmpq    %rdi, %rdx
    jl      .Lvector_loop

    # rdx now = rdi (number of elements processed in vector part)

.Lscalar_entry:
    # Process remaining elements: from rdx to r8
    cmpq    %r8, %rdx
    jge     .Lcleanup

.Lscalar_loop:
    vmovsd  0(%rsi, %rdx, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, 0(%rsi, %rdx, 8)
    incq    %rdx
    cmpq    %r8, %rdx
    jl      .Lscalar_loop

.Lcleanup:
    vzeroupper
    addq    $32, %rsp
    popq    %rax
    ret
