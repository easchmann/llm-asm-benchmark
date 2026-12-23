        .text
        .globl  gesummv
        .type   gesummv, @function

gesummv:
        # rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
        # xmm0=alpha, xmm1=beta
        
        # Move tmp to a callee-saved register that we preserve
        # Use r12 for tmp, but we must save/restore it
        push    %r12
        mov     %rcx, %r12              # r12 = tmp
        
        # Compute vectorizable count
        mov     %rdi, %rax
        and     $-4, %rax
        
        # r10 = row stride, r11 = i
        mov     %rdi, %r10
        shl     $3, %r10                # r10 = 8*n
        
        xor     %r11d, %r11d            # i = 0
        
.Lrow_loop:
        cmp     %rdi, %r11
        jge     .Ldone
        
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        
        xor     %ecx, %ecx              # j = 0
        
.Lvec_loop:
        cmp     %rax, %rcx
        jge     .Lvec_done
        
        vmovupd (%r8, %rcx, 8), %ymm4
        vmovupd (%rsi, %rcx, 8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        
        vmovupd (%rdx, %rcx, 8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        
        add     $4, %rcx
        jmp     .Lvec_loop

.Lvec_done:
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vmovhlps %xmm2, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        
        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vmovhlps %xmm3, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        
        mov     %rax, %rcx
.Lscalar_loop:
        cmp     %rdi, %rcx
        jge     .Lscalar_done
        
        movsd   (%rsi, %rcx, 8), %xmm4
        mulsd   (%r8, %rcx, 8), %xmm4
        addsd   %xmm4, %xmm2
        
        movsd   (%rdx, %rcx, 8), %xmm4
        mulsd   (%r8, %rcx, 8), %xmm4
        addsd   %xmm4, %xmm3
        
        inc     %rcx
        jmp     .Lscalar_loop

.Lscalar_done:
        movsd   %xmm2, (%r12, %r11, 8)  # tmp[i] = A_sum
        
        vmovsd  %xmm0, %xmm4, %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm1, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        movsd   %xmm4, (%r9, %r11, 8)   # y[i]
        
        add     %r10, %rsi              # A += stride
        add     %r10, %rdx              # B += stride
        
        inc     %r11
        jmp     .Lrow_loop

.Ldone:
        pop     %r12
        vzeroupper
        ret
        .size   gesummv, .-gesummv
