	.text
	.globl bicg
	.type bicg, @function

bicg:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# 16(%rsp) = r

	prologue:
		movq    16(%rsp), %r10      # r10 = base pointer for r

	# --- Step 1: Initialize output vectors to 0.0 ---

	# Initialize s (m elements)
	movq    %rdi, %r11
	pxor    %xmm2, %xmm2
init_s_loop:
	cmpq    $4, %r11
	jl      init_s_loop_end
	movupd  %xmm2, (%rcx)
	movupd  %xmm2, 16(%rcx)
	addq    $4, %rcx
	subq    $4, %r11
	jmp     init_s_loop
init_s_loop_end:
	movq    %rdi, %r11
	andq    $3, %r11
init_s_tail_loop:
	testq   %r11, %r11
	jz      init_s_done
	movsd   %xmm2, (%rcx)
	addq    $8, %rcx
	decq    %r11
	jmp     init_s_tail_loop
init_s_done:
	# Reset pointer for s to original value
	movq    %rdi, %r11
	subq    %r11, %rcx

	# Initialize q (n elements)
	movq    %rsi, %r11
	pxor    %xmm2, %xmm2
init_q_loop:
	cmpq    $4, %r11
	jl      init_q_loop_end
	movupd  %xmm2, (%r8)
	movupd  %xmm2, 16(%r8)
	addq    $4, %r8
	subq    $4, %r11
	jmp     init_q_loop
init_q_loop_end:
	movq    %rsi, %r11
	andq    $3, %r11
init_q_tail_loop:
	testq   %r11, %r11
	jz      init_q_done
	movsd   %xmm2, (%r8)
	addq    $8, %r8
	decq    %r11
	jmp     init_q_tail_loop
init_q_done:
	# Reset pointer for q to original value
	movq    %rsi, %r11
	subq    %r11, %r8

	# --- Step 2: Main loop over rows of A ---
	# r11 = i (row index)
	xorq    %r11, %r11

row_loop:
	cmpq    %rsi, %r11
	jge     epilogue

	movsd   (%r10), %xmm3
	addq    $8, %r10

	# --- Inner loop over columns (j) ---
	xorq    %rax, %rax      # j = 0

col_loop:
	cmpq    %rdi, %rax
	jge     col_loop_end

	prefetcht0 512(%rdx)

	vbroadcastsd (%r10-8), %ymm1
	movupd  (%rdx), %xmm2
	movupd  16(%rdx), %xmm4
	movupd  (%r9), %xmm5
	movupd  16(%r9), %xmm6
	vfmadd231pd %ymm1, %ymm2, %ymm2
	vfmadd231pd %ymm1, %ymm4, %ymm4
	vmovupd %ymm2, (%rcx)
	vmovupd %ymm4, 16(%rcx)
	vfmadd231pd %xmm3, %xmm2, %xmm5
	vfmadd231pd %xmm3, %xmm4, %xmm6
	vmovupd %xmm5, (%r8)
	vmovupd %xmm6, 16(%r8)

	addq    $32, %rdx
	addq    $32, %r9
	addq    $32, %rcx
	addq    $32, %r8
	addq    $4, %rax

	jmp     col_loop

col_loop_end:

	# Advance to next row
	addq    %rdi, %r11
	# Add m to row pointer r10 is already advanced
	movq    %rdi, %r11
	subq    %rdi, %r11

	jmp     row_loop

epilogue:
	ret
