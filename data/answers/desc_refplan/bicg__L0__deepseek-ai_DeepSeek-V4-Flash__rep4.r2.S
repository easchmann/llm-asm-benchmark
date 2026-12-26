        .globl bicg
        .text

bicg:
        # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
        mov     r10, 8(%rsp)             # r pointer

        # Clear s[0..m-1] with zeros (vector part + tail)
        mov     rax, rdi                 # m into rax
        and     rax, -4                  # r11 = m & ~3 (count for vector loop)
        mov     r11, rax
        xor     r12, r12                 # j = 0

.Lclear_s_vec:
        cmp     r12, r11
        jge     .Lclear_s_tail
        vxorps  %ymm0, %ymm0, %ymm0
        vmovups %ymm0, (%rcx,%r12,8)
        add     r12, 4
        jmp     .Lclear_s_vec

.Lclear_s_tail:
        cmp     r12, rdi
        jge     .Lrow_loop_init
        vxorpd  %xmm0, %xmm0, %xmm0
        movsd   %xmm0, (%rcx,%r12,8)
        inc     r12
        jmp     .Lclear_s_tail

.Lrow_loop_init:
        xor     r13, r13                 # i = 0

.Lrow_loop:
        cmp     r13, rsi
        jge     .Ldone

        # Precompute row pointer advance: byte size = m * 8
        mov     rax, rdi
        shl     rax, 3                   # m * 8
        mov     r14, rax                 # keep for later

        # ymm2 = 0, ymm3 = broadcast r[i]
        vxorpd  %ymm2, %ymm2, %ymm2
        vbroadcastsd %ymm3, (%r10)       # r[i]

        # Vector loop for j = 0 .. r11-1
        xor     r12, r12                 # j = 0
.Lvector_loop:
        cmp     r12, r11
        jge     .Lvector_done
        # load A[i][j..j+3] in ymm4
        vmovupd %ymm4, (%rdx,%r12,8)
        # load p[j..j+3] in ymm5
        vmovupd %ymm5, (%r9,%r12,8)
        # ymm2 += A * p
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm2, %ymm2, %ymm5
        # s[j..] += A * r[i]
        vmulpd  %ymm5, %ymm4, %ymm3
        vmovupd %ymm6, (%rcx,%r12,8)
        vaddpd  %ymm6, %ymm6, %ymm5
        vmovupd %ymm6, (%rcx,%r12,8)
        add     r12, 4
        jmp     .Lvector_loop

.Lvector_done:
        # Reduce ymm2 to scalar in xmm0 (lower 64-bit)
        vextractf128 $1, %ymm2, %xmm1
        vaddpd  %xmm0, %xmm2, %xmm1
        vhaddpd %xmm0, %xmm0, %xmm0     # sum in low 64 bits

        # Scalar tail: j = r11 .. m-1
        mov     r12, r11
.Lscalar_tail:
        cmp     r12, rdi
        jge     .Lstore_q
        # load A[i][j]
        movsd   (%rdx,%r12,8), %xmm4
        # sum += A * p[j]
        movsd   (%r9,%r12,8), %xmm5
        mulsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm0
        # s[j] += A * r[i]
        movsd   %xmm4, %xmm6
        mulsd   %xmm3, %xmm6            # A * r[i]
        addsd   (%rcx,%r12,8), %xmm6
        movsd   %xmm6, (%rcx,%r12,8)
        inc     r12
        jmp     .Lscalar_tail

.Lstore_q:
        # q[i] = sum
        movsd   %xmm0, (%r8,%r13,8)

        # Advance pointers: A += m*8, r += 8, q += 8, i++
        add     rdx, r14
        add     r10, 8
        add     r8, 8
        inc     r13
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        ret
