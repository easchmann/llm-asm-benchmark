.text
.globl scal
.type scal, @function

scal:
    # System V AMD64 ABI:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double *)
    
    # Early exit if n <= 0 (spec says n >= 1, but defensive)
    test    %rdi, %rdi
    jle     .Lreturn

    # Broadcast scalar a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector loop limit: largest multiple of 4 <= n
    mov     %rdi, %rax
    and     $-4, %rax                 # rax = n_vec (multiple of 4)
    test    %rax, %rax
    je      .Lscalar                  # n < 4, skip vector loop

    # Vector loop: process 4 doubles per iteration
    xor     %rcx, %rcx                # rcx = element index i
.Lvector:
    vmovupd (%rsi, %rcx, 8), %ymm1    # load 4 doubles
    vmulpd  %ymm0, %ymm1, %ymm1       # multiply by a
    vmovupd %ymm1, (%rsi, %rcx, 8)    # store back
    add     $4, %rcx
    cmp     %rax, %rcx
    jl      .Lvector

    # Scalar cleanup: process remaining 0-3 elements
.Lscalar:
    cmp     %rdi, %rcx
    jge     .Lcleanup

.Lscalar_loop:
    vmovsd  (%rsi, %rcx, 8), %xmm1    # load one double
    vmulsd  %xmm0, %xmm1, %xmm1       # multiply by a (low lane of xmm0)
    vmovsd  %xmm1, (%rsi, %rcx, 8)    # store back
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lscalar_loop

.Lcleanup:
    vzeroupper                        # clear upper YMM state for SSE compatibility
.Lreturn:
    ret

.size scal, .-scal
