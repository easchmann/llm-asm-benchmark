        .globl bicg
        .text

bicg:
        # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p
        # r is at 8(%rsp) on entry
        mov     8(%rsp), %r10           # r pointer

        # Save m in r11, n in r12 (caller-saved, but we save them to callee-saved to preserve)
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        
        mov     %rdi, %r11              # r11 = m
        mov     %rsi, %r12              # r12 = n
        mov     %rcx, %r13              # r13 = s
        mov     %r8, %r14               # r14 = q
        mov     %r9, %r15               # r15 = p
        
        # Compute m & ~3 for vector count
        mov     %rdi, %rax
        and     $-4, %rax
        mov     %rax, %r8               # r8 = m & ~3 (vector count)

        # Register allocation after this:
        # rdi = m, rsi = n, rdx = A, rcx (free), r8 = vector count
        # r10 = r pointer, r11 = m, r12 = n, r13 = s, r14 = q, r15 = p

        # Clear s[0..m-1]
        xor     %ecx, %ecx              # j = 0
.Lclear_s_vec:
        cmp     %r8, %rcx
        jge     .Lclear_s_tail
        vxorps  %ymm0, %ymm0, %ymm0
        vmovups %ymm0, (%r13,%rcx,8)
        add     $4, %rcx
        jmp     .Lclear_s_vec

.Lclear_s_tail:
        cmp     %r11, %rcx
        jge     .Lrow_loop_init
        vxorpd  %xmm0, %xmm0, %xmm0
        movsd   %xmm0, (%r13,%rcx,8)
        inc     %rcx
        jmp     .Lclear_s_tail

.Lrow_loop_init:
        xor     %esi, %esi              # i = 0
        mov     %r11, %rax
        shl     $3, %rax
        mov     %rax, %rcx              # row byte stride = m*8

.Lrow_loop:
        cmp     %r12, %rsi
        jge     .Ldone

        # ymm2 = 0 (accumulator for q), ymm3 = broadcast r[i]
        vxorpd  %ymm2, %ymm2, %ymm2
        vbroadcastsd (%r10), %ymm3

        # Vector loop: j = 0 to r8-1
        xor     %edi, %edi              # j = 0
.Lvector_loop:
        cmp     %r8, %rdi
        jge     .Lvector_done
        vmovupd (%rdx,%rdi,8), %ymm4    # A[i][j..j+3]
        vmovupd (%r15,%rdi,8), %ymm5    # p[j..j+3]

        # q accumulator: ymm2 += A * p
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        # s[j..] += A * r[i]
        vmulpd  %ymm4, %ymm3, %ymm6
        vmovupd (%r13,%rdi,8), %ymm7
        vaddpd  %ymm6, %ymm7, %ymm7
        vmovupd %ymm7, (%r13,%rdi,8)

        add     $4, %rdi
        jmp     .Lvector_loop

.Lvector_done:
        # Reduce ymm2 to scalar (sum all 4 lanes)
        vextractf128 $1, %ymm2, %xmm0
        vaddpd  %xmm0, %xmm2, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     # low 64-bit = sum

        # Scalar tail: j = r8 .. m-1
        mov     %r8, %rdi
.Lscalar_tail:
        cmp     %r11, %rdi
        jge     .Lstore_q
        movsd   (%rdx,%rdi,8), %xmm4    # A[i][j]
        movsd   (%r15,%rdi,8), %xmm5    # p[j]
        mulsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm0            # sum += A*p

        movsd   %xmm4, %xmm6
        mulsd   %xmm3, %xmm6            # A * r[i]
        addsd   (%r13,%rdi,8), %xmm6
        movsd   %xmm6, (%r13,%rdi,8)

        inc     %rdi
        jmp     .Lscalar_tail

.Lstore_q:
        movsd   %xmm0, (%r14,%rsi,8)    # q[i] = sum

        # Advance pointers
        add     %rcx, %rdx              # A += m*8
        add     $8, %r10                # r += 8
        add     $8, %r14                # q += 8
        inc     %rsi                    # i++
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
