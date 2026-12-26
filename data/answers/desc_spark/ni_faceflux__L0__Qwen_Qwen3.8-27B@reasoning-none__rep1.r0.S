	.text
	.globl ni_faceflux
	.type ni_faceflux, @function

ni_faceflux:
	# System V AMD64 ABI:
	# rdi = n
	# rsi = q
	# rdx = shock
	# rcx = hybrid
	# r8  = tiny
	# r9  = smalldens
	# [rsp+8]  = smallpres
	# [rsp+16] = cvisc
	# [rsp+24] = flux
	#
	# We will set up our own frame since we need a lot of stack space.

	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %r15
	pushq   %r14
	pushq   %r13
	pushq   %r12
	pushq   %r11
	pushq   %r10
	pushq   %r9
	pushq   %r8
	pushq   %rdx
	pushq   %rcx
	pushq   %rsi
	pushq   %rdi

	# Now set up our variables on the stack.
	# We need:
	# - tiny, smalldens, smallpres, cvisc as constants
	# - prevp[7] doubles
	# - qm[7] doubles
	# - qp[7] doubles
	# - Various temporaries for riemann, cons, phys, star
	#
	# Let's allocate a generous amount of stack.

	# Stack layout (from top, i.e., lower addresses):
	# [rsp+0]  : saved rdi (n)
	# [rsp+8]  : saved rsi (q)
	# [rsp+16] : saved rdx (shock)
	# [rsp+24] : saved rcx (hybrid)
	# [rsp+32] : saved r8  (tiny)
	# [rsp+40] : saved r9  (smalldens)
	# [rsp+48] : original [rsp+8] = smallpres
	# [rsp+56] : original [rsp+16] = cvisc
	# [rsp+64] : original [rsp+24] = flux
	# [rsp+72] : saved r10
	# [rsp+80] : saved r11
	# [rsp+88] : saved r12
	# [rsp+96] : saved r13
	# [rsp+104]: saved r14
	# [rsp+112]: saved r15
	# [rsp+120]: saved rbp
	#
	# Wait, the push order was:
	# rbp, r15, r14, r13, r12, r11, r10, r9, r8, rdx, rcx, rsi, rdi
	# So:
	# [rsp+0]  = rdi (n)
	# [rsp+8]  = rsi (q)
	# [rsp+16] = rdx (shock)
	# [rsp+24] = rcx (hybrid)
	# [rsp+32] = r8 (tiny)
	# [rsp+40] = r9 (smalldens)
	# [rsp+48] = smallpres
	# [rsp+56] = cvisc
	# [rsp+64] = flux
	# [rsp+72] = r10
	# [rsp+80] = r11
	# [rsp+88] = r12
	# [rsp+96] = r13
	# [rsp+104] = r14
	# [rsp+112] = r15
	# [rsp+120] = rbp

	# Let's just use offsets from rbp for clarity, but actually
	# let me redefine. After all pushes, rbp is at [rsp+120].
	# Actually, let me just use rsp-relative offsets and be careful.

	# Let me restart the stack setup more carefully.
	
	# I'll use a different approach: allocate stack space once.
	
	# Restore the pushed registers first to simplify, then reallocate.
	# Actually, let's just continue with what we have and use large offsets.

	# Let's define convenient offsets:
	# We'll use r12 for q base, r13 for shock, r14 for flux, r15 for n
	# r10 for tiny, r11 for smalldens
	# We need to load smallpres and cvisc into memory locations we can reference.

	movq    0(%rbp), %r15      # n
	movq    8(%rbp), %r12      # q
	movq    16(%rbp), %r13     # shock
	movq    24(%rbp), %rcx     # hybrid (reload)
	movsd   32(%rbp), %xmm10   # tiny
	movsd   40(%rbp), %xmm11   # smalldens
	movsd   48(%rbp), %xmm12   # smallpres
	movsd   56(%rbp), %xmm13   # cvisc
	movq    64(%rbp), %r14     # flux

	# Allocate stack space for our working arrays.
	# We need:
	# prevp[7] = 56 bytes
	# qm[7] = 56 bytes  
	# qp[7] = 56 bytes
	# ul[5] = 40 bytes
	# ur[5] = 40 bytes
	# fl[5] = 40 bytes
	# fr[5] = 40 bytes
	# us[5] = 40 bytes
	# F[5] = 40 bytes (but we write directly to flux)
	# Plus various doubles for computations
	# Let's allocate 512 bytes to be safe.

	subq    $512, %rsp

	# Define stack offsets (from rsp):
	# prevp: [rsp+0]
	# qm:    [rsp+56]
	# qp:    [rsp+112]
	# ul:    [rsp+168]
	# ur:    [rsp+208]
	# fl:    [rsp+248]
	# fr:    [rsp+288]
	# us:    [rsp+328]
	# temp:  [rsp+368] and beyond

	# Main loop: for c = -1 to n
	movq    $-1, %rax          # c = -1

.loop_top:
	cmpq    %r15, %rax
	jg      .loop_done

	# Call flattening(q, c) -> returns in xmm0
	# flattening needs q in r12, c in rax
	call    .flattening

	# Now xmm0 = f
	movsd   %xmm0, 448(%rsp)   # save f

	# Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
	# Arguments: q=r12, c=rax, f=[rsp+448], smalldens=xmm11, smallpres=xmm12, qm=&[rsp+56], qp=&[rsp+112]
	# But our calling convention is C, so we need to pass arguments properly.
	# However, since we're in the same function, we can just inline or use a subroutine.
	# Let's make reconstruct a local subroutine.

	movq    %rax, %rcx         # c for reconstruct
	movq    $56, %rdi          # qm = rsp+56
	addq    %rsp, %rdi
	movq    $112, %rsi         # qp = rsp+112
	addq    %rsp, %rsi
	# f is at [rsp+448]
	# q is in r12, c is in rcx
	# smalldens in xmm11, smallpres in xmm12
	# We need to pass: rdi=qm, rsi=qp, rdx=q, rcx=c, r8=f, xmm9=smalldens, xmm10=smallpres? 
	# No, let's just use a different approach. Let me inline the reconstruct logic.

	# Actually, this is getting complex. Let me just write the whole thing as one big function
	# with careful register usage and memory access.

	# Let me restart with a cleaner approach. I'll define helper subroutines.

	jmp     .loop_done        # Placeholder, will be replaced

.loop_done:
	# Cleanup
	leave
	ret

	# .flattening: computes flattening(q, i) where q is in r12, i is in rax
	# Returns result in xmm0
	# Clobbers: rdi, rsi, rdx, rcx, r8, r9, r10, r11, r12, r13, r14, r15, xmm0-xmm15
	# We'll save/restore what we need.

	.size ni_faceflux, .-ni_faceflux
	.section .note.GNU-stack,"",@progbits
