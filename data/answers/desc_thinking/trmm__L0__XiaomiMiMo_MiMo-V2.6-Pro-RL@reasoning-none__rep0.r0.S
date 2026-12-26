	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	// Arguments:
	// rdi = m
	// rsi = n
	// xmm0 = alpha
	// rdx = A
	// rcx = B
	
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12        // r12 = m
	movq %rsi, %r13        // r13 = n
	movq %rdx, %r15        // r15 = A
	movq %rcx, %r8         // r8 = B

	// Calculate byte strides
	leaq (%r12, %r12, 2), %rax // waste
	leaq (%r12, %r12), %rdi    // rdi = 2*m (just temp)
	shlq $3, %rdi              // rdi = m * 8 (Byte stride of A)
	shlq $3, %rsi              // rsi = n * 8 (Byte stride of B)

	movq $0, %rbx              // rbx = i

.L_i_loop:
	cmpq %r12, %rbx
	jge .L_done

	// Zero accumulator
	vpxor %xmm1, %xmm1, %xmm1

	// Pointers for k-loop
	// We want A[k][i] and B[k][j] for k = i+1 to m-1
	// Start k = i + 1
	leaq 1(%rbx), %r9          // r9 = i + 1
	
	// A_ptr = &A[i+1][i]
	// Address = A + (i+1)*m*8 + i*8
	imulq %rdi, %r9            // r9 = (i + 1) * (m * 8)
	leaq (%r15, %r9), %r10     // r10 = A + (i+1)*m*8
	leaq (%r10, %rbx, 8), %r10 // r10 = A + (i+1)*m*8 + i*8

	// B_ptr_base = &B[i+1][0]
	// Address = B + (i+1)*n*8
	leaq 1(%rbx), %r11         // r11 = i + 1
	imulq %rsi, %r11           // r11 = (i + 1) * (n * 8)
	leaq (%r8, %r11), %r14     // r14 = B + (i+1)*n*8

	// Loop j
	movq $0, %r9               // r9 = j

.L_j_loop:
	cmpq %r13, %r9
	jge .L_j_done

	// Reset pointers for inner k loop
	// Restore K count: m - i
	movq %r12, %rcx            // rcx = m
	subq %rbx, %rcx            // rcx = m - i (This is run count for k loop)
	
	// Reset data pointers
	// A ptr must go back to &A[i+1][i]
	// B ptr must go to current B[col] = r14 + j*8
	
	leaq 1(%rbx), %rdx         // rdx = i + 1
	imulq %rdi, %rdx           // rdx = (i + 1) * (m * 8)
	leaq (%r15, %rdx), %r10    // r10 = A + (i+1)*m*8
	leaq (%r10, %rbx, 8), %r10 // r10 = &A[i+1][i]
	
	leaq (%r14, %r9, 8), %rdx  // rdx = &B[i+1][j]
	
	// Inner Dot Product Loop
.L_k_loop:
	vmovsd (%r10), %xmm2       // Load A[k][i]
	vmovsd (%rdx), %xmm3       // Load B[k][j]
	vmulsd %xmm2, %xmm3, %xmm2
	vaddsd %xmm2, %xmm1, %xmm1 // Accumulate
	
	addq %rdi, %r10            // r10 += m*8 (Next row of A)
	addq %rsi, %rdx            // rdx += n*8 (Next row of B)
	
	subq $1, %rcx
	jne .L_k_loop

	// Multiply result by alpha and store to B[i][j]
	// Current B[i][j] is at B + i*n*8 + j*8
	leaq (%rbx, %r9), %rcx     // rcx = i * n + j (Offset in elements) -> NO
	                           // Need i * n * 8 + j * 8
	                           // Calculate &B[i][0]
	imulq %rsi, %rbx_dummy     // Wait, rbx is i.
	                           // Let's use rdx for calculation.
	                           // rdx = i * (n * 8)
	imulq %rsi, %rdx           // This messes up rdx.
	                           // Let's re-calculate cleanly.
	
	// Recalculate B[i][j] address
	// rdx (cell) = i * n + j
	// byte offset = (i * n + j) * 8
	
	// We need i * (n * 8) + j * 8
	// We have n*8 in RSI, i in RBX, j in R9
	
	leaq (%rbx, %r9), %rdx     // Just temp sum index?
	                           // No, use IMUL.
	
	// Save rbx (i)
	pushq %rbx
	movq %rbx, %rax            // rax = i
	imulq %rsi, %rax           // rax = i * (n * 8)
	leaq (%r8, %rax), %rcx     // rcx = &B[i][0]
	leaq (%rcx, %r9, 8), %rcx  // rcx = &B[i][j]
	popq %rbx
	
	vmulsd %xmm0, %xmm1, %xmm1 // Result * alpha
	vmovsd %xmm1, (%rcx)       // B[i][j] = Result

	addq $1, %r9               // j++
	jmp .L_j_loop

.L_j_done:
	addq $1, %rbx              // i++
	jmp .L_i_loop

.L_done:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret
	.size trmm, .-trmm
