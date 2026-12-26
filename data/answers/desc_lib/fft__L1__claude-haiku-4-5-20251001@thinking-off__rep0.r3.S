.globl fft

fft:
    # rdi = n
    # rsi = tw (twiddle factors)
    # rdx = x (input)
    # rcx = y (output)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack to 16 bytes
    
    # Handle n=1 case
    cmpq $1, %rdi
    jne .Ln_gt_1
    movsd (%rdx), %xmm0   # load x[0].real
    movsd 8(%rdx), %xmm1  # load x[0].imag
    movsd %xmm0, (%rcx)   # store y[0].real
    movsd %xmm1, 8(%rcx)  # store y[0].imag
    jmp .Ldone
    
.Ln_gt_1:
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = tw
    movq %rdx, %r14        # r14 = x
    movq %rcx, %r15        # r15 = y
    
    # Outer loop: k from 0 to n-1
    xorq %rbx, %rbx        # rbx = k
    
.Lk_loop:
    cmpq %rbx, %r12
    jle .Ldone
    
    # Initialize accumulator for y[k]
    vpxor %xmm2, %xmm2, %xmm2     # acc_real = 0
    vpxor %xmm3, %xmm3, %xmm3     # acc_imag = 0
    
    # Inner loop: j from 0 to n-1
    xorq %r8, %r8          # r8 = j
    
.Lj_loop:
    cmpq %r8, %r12
    jle .Lj_loop_end
    
    # Load x[j] = x[2*j] + i*x[2*j+1]
    movq %r8, %rax
    salq $1, %rax
    movsd (%r14,%rax,8), %xmm0       # x[j].real
    movsd 8(%r14,%rax,8), %xmm1      # x[j].imag
    
    # Calculate twiddle index: (j*k) mod n
    movq %r8, %rax
    imulq %rbx, %rax       # rax = j*k
    movq %rax, %rdx
    xorq %rdx, %rdx        # clear rdx for division
    movq %r8, %rax
    imulq %rbx, %rax       # rax = j*k again
    movq %r12, %rcx
    divq %rcx              # rax = quotient, rdx = remainder = (j*k) mod n
    movq %rdx, %rax        # rax = twiddle_idx
    
    # Load twiddle factor w[(j*k) mod n]
    movq %r12, %rcx
    shrq $1, %rcx         # rcx = n/2
    cmpq %rcx, %rax
    jge .Ltw_negative
    
    # twiddle_idx < n/2: use tw[twiddle_idx]
    movq %rax, %r9
    salq $1, %r9
    movsd (%r13,%r9,8), %xmm4        # tw[idx].real
    movsd 8(%r13,%r9,8), %xmm5       # tw[idx].imag
    jmp .Ltw_loaded
    
.Ltw_negative:
    # twiddle_idx >= n/2: use -tw[twiddle_idx - n/2]
    movq %rax, %r9
    subq %rcx, %r9
    salq $1, %r9
    movsd (%r13,%r9,8), %xmm4        # tw[idx - n/2].real
    movsd 8(%r13,%r9,8), %xmm5       # tw[idx - n/2].imag
    movsd .Lsign_bit(%rip), %xmm6
    xorpd %xmm6, %xmm4                # negate real part
    xorpd %xmm6, %xmm5                # negate imag part
    
.Ltw_loaded:
    # Complex multiply: x[j] * w
    # (a + bi) * (c + di) = (ac - bd) + (ad + bc)i
    movsd %xmm0, %xmm6    # copy x.real
    movsd %xmm1, %xmm7    # copy x.imag
    
    mulsd %xmm4, %xmm6    # x.real * w.real
    mulsd %xmm5, %xmm7    # x.imag * w.imag
    subsd %xmm7, %xmm6    # real = x.real*w.real - x.imag*w.imag
    
    mulsd %xmm5, %xmm0    # x.real * w.imag
    mulsd %xmm4, %xmm1    # x.imag * w.real
    addsd %xmm1, %xmm0    # imag = x.real*w.imag + x.imag*w.real
    
    # Add to accumulator
    addsd %xmm6, %xmm2    # acc_real += product.real
    addsd %xmm0, %xmm3    # acc_imag += product.imag
    
    incq %r8
    jmp .Lj_loop
    
.Lj_loop_end:
    # Store y[k] = acc_real + i*acc_imag
    movq %rbx, %rax
    salq $1, %rax
    movsd %xmm2, (%r15,%rax,8)       # y[k].real
    movsd %xmm3, 8(%r15,%rax,8)      # y[k].imag
    
    incq %rbx
    jmp .Lk_loop
    
.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .data
.Lsign_bit: .quad 0x8000000000000000
