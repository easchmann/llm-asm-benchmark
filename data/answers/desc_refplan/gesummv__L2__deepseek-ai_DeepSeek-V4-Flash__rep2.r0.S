        .text
        .globl  gesummv
        .type   gesummv, @function

gesummv:
        # Save the possibly used registers (none caller-saved to be restored)
        # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
        # xmm0 = alpha, xmm1 = beta

        # Compute the row stride in bytes = 8 * n
        mov     %rdi, %r11              # r11 = n
        shl     $3, %r11                # r11 = 8 * n (row stride)

        # Compute the number of vectorizable columns: rax = n & ~3
        mov     %rdi, %rax
        and     $-4, %rax               # rax = floor(n/4)*4

        xor     %r10d, %r10d            # i = 0

.Lrow_loop:
        cmp     %rdi, %r10
        jge     .Ldone                  # if i >= n, exit

        # Clear accumulators ymm2 (for A) and ymm3 (for B)
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        # Vector part: for j = 0; j < rax; j += 4
        xor     %r11d, %r11d            # j = 0  (use r11 as j, row stride in r12)
        
        # Re-load row stride into r12 since we clobbered r11
        mov     %rdi, %r12
        shl     $3, %r12                # r12 = row stride (bytes)

        # We need pointers to A and B rows; we'll use rsi and rdx as base row pointers
        mov     %rsi, %r13              # save A row pointer
        mov     %rdx, %r14              # save B row pointer

        xor     %r11d, %r11d            # j = 0
.Lvec_loop:
        cmp     %rax, %r11
        jge     .Lvec_done

        # load x[j..j+3]
        vmovupd (%r8, %r11, 8), %ymm4   # ymm4 = x[j:j+3]

        # A row * x
        vmovupd (%r13, %r11, 8), %ymm5  # ymm5 = A[i][j:j+3]
        vmulpd  %ymm4, %ymm5, %ymm5     # ymm5 = A*x
        vaddpd  %ymm5, %ymm2, %ymm2     # accumulate A

        # B row * x
        vmovupd (%r14, %r11, 8), %ymm5  # ymm5 = B[i][j:j+3]
        vmulpd  %ymm4, %ymm5, %ymm5     # ymm5 = B*x
        vaddpd  %ymm5, %ymm3, %ymm3     # accumulate B

        add     $4, %r11                # j += 4
        jmp     .Lvec_loop

.Lvec_done:
        # Reduce ymm2 to a scalar (A row sum)
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2     # lower 128 sum
        vmovhlps %xmm2, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2     # low scalar = A_sum

        # Reduce ymm3 to a scalar (B row sum)
        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vmovhlps %xmm3, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3     # low scalar = B_sum

        # Scalar remainder part: for j = rax; j < n; j++
        # We have j in r11 currently = rax after loop, but we’ll recompute:
        mov     %rax, %r11
.Lscalar_loop:
        cmp     %rdi, %r11
        jge     .Lscalar_done

        # A[i][j] * x[j]
        movsd   (%r13, %r11, 8), %xmm4  # xmm4 = A[i][j]
        mulsd   (%r8, %r11, 8), %xmm4   # xmm4 = A[i][j]*x[j]
        addsd   %xmm4, %xmm2            # add to A_sum

        # B[i][j] * x[j]
        movsd   (%r14, %r11, 8), %xmm4  # xmm4 = B[i][j]
        mulsd   (%r8, %r11, 8), %xmm4   # xmm4 = B[i][j]*x[j]
        addsd   %xmm4, %xmm3            # add to B_sum

        inc     %r11
        jmp     .Lscalar_loop

.Lscalar_done:
        # Store tmp[i] = A_sum
        movsd   %xmm2, (%rcx, %r10, 8)

        # Compute y[i] = alpha*A_sum + beta*B_sum
        # We keep alpha and beta in xmm0, xmm1
        vmovsd  %xmm0, %xmm4, %xmm4     # copy alpha
        vmulsd  %xmm2, %xmm4, %xmm4     # alpha*A_sum
        vmovsd  %xmm1, %xmm5, %xmm5     # copy beta
        vmulsd  %xmm3, %xmm5, %xmm5     # beta*B_sum
        vaddsd  %xmm5, %xmm4, %xmm4     # alpha*A_sum + beta*B_sum
        movsd   %xmm4, (%r9, %r10, 8)   # store y[i]

        # Advance row pointers: A += row_stride, B += row_stride
        add     %r12, %r13
        add     %r12, %r14

        inc     %r10                    # i++
        # Restore rsi, rdx from saved r13, r14 (they now point to next rows)
        mov     %r13, %rsi
        mov     %r14, %rdx

        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        ret
        .size   gesummv, .-gesummv
