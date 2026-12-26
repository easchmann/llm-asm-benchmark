        .text
        .globl  nrm2
        .type   nrm2, @function

nrm2:
        # Prologue
        push    %rbp
        mov     %rsp, %rbp

        # Save used registers (callee-saved)
        push    %rbx
        push    %r12
        push    %r13

        # Initialize sum accumulator
        vxorpd  %ymm0, %ymm0, %ymm0          # ymm0 = 0.0 (packed 4 doubles)
        vxorpd  %xmm1, %xmm1, %xmm1          # xmm1 = 0.0 (for remainder)

        # n in %rdi, x in %rsi
        mov     %rdi, %rax                   # copy n
        mov     %rsi, %rcx                   # copy x

        # Compute number of 4-element chunks
        mov     %rax, %rdx
        shr     $2, %rdx                     # rdx = n / 4
        jz      .Lremainder                  # if zero, skip loop

        # Main AVX2 loop: process 4 doubles at a time
.Lloop:
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm2, %ymm2, %ymm2          # square each
        vaddpd  %ymm2, %ymm0, %ymm0          # accumulate

        add     $32, %rcx                    # advance by 4 doubles
        dec     %rdx
        jnz     .Lloop

        # Horizontal sum of ymm0 into xmm0 (just use scalar fallback)
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0          # xmm0 = low + high
        vhaddpd %xmm0, %xmm0, %xmm0          # horizontal add (two doubles)
        vmovsd  %xmm0, %xmm1                 # move scalar result into xmm1

        # Handle remainder (0 to 3 elements)
.Lremainder:
        mov     %rax, %rdx
        and     $3, %rdx                     # rdx = n % 4
        jz      .Ldone                       # none left

        # Process remaining elements scalar
        xor     %ebx, %ebx
.Lremloop:
        movsd   (%rcx,%rbx,8), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        inc     %rbx
        cmp     %rdx, %rbx
        jl      .Lremloop

.Ldone:
        # Compute sqrt
        sqrtsd  %xmm1, %xmm0

        # Restore registers
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   nrm2, .-nrm2
