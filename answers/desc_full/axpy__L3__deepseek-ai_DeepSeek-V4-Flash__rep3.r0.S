.globl axpy
.text

axpy:
    # Save callee-saved registers if needed (none used)
    
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    # Copy a to a stack location to preserve it for scalar tail
    subq    $8, %rsp                # allocate 8 bytes
    movsd   %xmm0, (%rsp)           # store a on stack

    # Vector loop: process 4 doubles at a time using AVX
    mov     %rdi, %rcx              # rcx = n
    shr     $2, %rcx                # rcx = n/4 (integer)
    test    %rcx, %rcx
    jz      .Lscalar_only           # if less than 4, go directly to scalar

    # Broadcast a into all lanes
    vbroadcastsd (%rsp), %ymm1      # ymm1 = {a,a,a,a}

    xor     %rax, %rax              # i = 0
.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm0    # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2    # y[i..i+3] (input)
    vfmadd231pd %ymm0, %ymm1, %ymm2 # ymm2 = a*x + y
    vmovupd %ymm2, (%rdx,%rax,8)    # store back
    addq    $4, %rax
    decq    %rcx
    jnz     .Lvector_loop

    # Remainder count = n % 4
    mov     %rdi, %rcx
    and     $3, %rcx                # rcx = remainder
    jz      .Ldone                  # if zero, done

    # Adjust pointers to start of remainder
    leaq    (%rsi,%rax,8), %rsi     # rsi = x + i
    leaq    (%rdx,%rax,8), %rdx     # rdx = y + i
    jmp     .Lscalar_loop

.Lscalar_only:
    # n < 4, start from beginning
    mov     %rdi, %rcx              # rcx = n (1..3)
    # If n == 0? problem guarantees n>=1, but safe.

.Lscalar_loop:
    # Load a from stack
    movsd   (%rsp), %xmm1           # xmm1 = a
    movsd   (%rsi), %xmm0           # xmm0 = x[i]
    movsd   (%rdx), %xmm2           # xmm2 = y[i]
    mulsd   %xmm1, %xmm0            # xmm0 = a * x[i]
    addsd   %xmm0, %xmm2            # xmm2 = a*x[i] + y[i]
    movsd   %xmm2, (%rdx)           # store back
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    addq    $8, %rsp                # restore stack
    ret
