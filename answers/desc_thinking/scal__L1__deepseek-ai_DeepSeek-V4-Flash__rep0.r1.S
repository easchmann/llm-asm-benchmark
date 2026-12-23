        .text
        .globl  scal
        .type   scal, @function

scal:
        # System V ABI: 
        #   rdi = n (long)
        #   xmm0 = a (double)
        #   rsi = x (double*)
        
        # Save original pointer and handle vectorized portion
        mov     %rdi, %rax              # rax = n
        mov     %rax, %rcx
        shr     $2, %rcx                # rcx = n / 4 (number of groups of 4)
        test    %rcx, %rcx
        jz      .Lhandle_tail           # if less than 4 elements, go to tail

        # Broadcast scalar a to all lanes in YMM1
        vbroadcastsd    %xmm0, %ymm1

.Lloop4:
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi)
        add     $32, %rsi               # move to next 4 doubles (32 bytes)
        dec     %rcx
        jnz     .Lloop4

.Lhandle_tail:
        # now rsi points to the remainder (0..3 elements)
        mov     %rax, %rcx
        and     $3, %rcx                # remainder count
        jz      .Ldone

.Lloop1:
        movsd   (%rsi), %xmm2
        mulsd   %xmm0, %xmm2            # multiply by a (in xmm0)
        movsd   %xmm2, (%rsi)
        add     $8, %rsi
        dec     %rcx
        jnz     .Lloop1

.Ldone:
        vzeroupper                      # clear upper AVX state
        ret

        .size   scal, .-scal
