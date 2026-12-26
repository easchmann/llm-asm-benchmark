        .globl bicg
        .text

bicg:
        # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     48(%rsp), %r10          # r pointer (after 5 pushes, offset = 8+40=48)
        
        # Compute m & ~3 for vector count
        mov     %rdi, %rax
        and     $-4, %rax
        mov     %rax, %r11              # r11 = m & ~3

        # Register allocation:
        # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
        # r10 = r pointer, r11 = vector count, r12 = j, r13 = i (row index)
        # r14 = row byte stride, r15 = m (preserved copy)

        mov     %rdi, %r15              # save m in r15
        mov     %rsi, %rbx              # save n in rbx (but we'll use rsi as counter)

        # Clear s[0..m-1]
        xor     %r12, %r12              # j = 0
.Lclear_s_vec:
        cmp     %r11, %r12
        jge     .Lclear_s_tail
        vxorps  %ymm0, %ymm0, %ymm0
        vmovups %ymm0, (%rcx,%r12,8)
        add     $4, %r12
        jmp     .Lclear_s_vec

.Lclear_s_tail:
        cmp     %r15, %r12
        jge     .Lrow_loop_init
        vxorpd  %xmm0, %xmm0, %xmm0
        movsd   %xmm0, (%rcx,%r12,8)
        inc     %r12
        jmp     .Lclear_s_tail

.Lrow_loop_init:
        xor     %r13, %r13              # i = 0
        mov     %r15, %rax
        shl     $3, %rax
        mov     %rax, %r14              # row byte stride = m*8

.Lrow_loop:
        cmp     %rbx, %r13
        jge     .Ldone

        # ymm2 = 0 (accumulator for q), ymm3 = broadcast r[i]
        vxorpd  %ymm2, %ymm2, %ymm2
        vbroadcastsd (%r10), %ymm3

        # Vector loop: j = 0 to r11-1
        xor     %r12, %r12
.Lvector_loop:
        cmp     %r11, %r12
        jge     .Lvector_done
        vmovupd (%rdx,%r12,8), %ymm4    # A[i][j..j+3]
        vmovupd (%r9,%r12,8), %ymm5     # p[j..j+3]

        # q accumulator: ymm2 += A * p
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        # s[j..] += A * r[i]
        vmulpd  %ymm4, %ymm3, %ymm6
        vmovupd (%rcx,%r12,8), %ymm7
        vaddpd  %ymm6, %ymm7, %ymm7
        vmovupd %ymm7, (%rcx,%r12,8)

        add     $4, %r12
        jmp     .Lvector_loop

.Lvector_done:
        # Reduce ymm2 to scalar (sum all 4 lanes)
        vextractf128 $1, %ymm2, %xmm0
        vaddpd  %xmm0, %xmm2, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     # low 64-bit = sum

        # Scalar tail: j = r11 .. m-1
        mov     %r11, %r12
.Lscalar_tail:
        cmp     %r15, %r12
        jge     .Lstore_q
        movsd   (%rdx,%r12,8), %xmm4    # A[i][j]
        movsd   (%r9,%r12,8), %xmm5     # p[j]
        mulsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm0            # sum += A*p

        movsd   %xmm4, %xmm6
        mulsd   %xmm3, %xmm6            # A * r[i]
        addsd   (%rcx,%r12,8), %xmm6
        movsd   %xmm6, (%rcx,%r12,8)

        inc     %r12
        jmp     .Lscalar_tail

.Lstore_q:
        movsd   %xmm0, (%r8,%r13,8)     # q[i] = sum

        # Advance pointers
        add     %r14, %rdx              # A += m*8
        add     $8, %r10                # r += 8
        add     $8, %r8                 # q += 8
        inc     %r13                    # i++
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
